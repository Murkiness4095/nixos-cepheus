// SPDX-License-Identifier: MIT
#include <Uefi.h>
#include <Guid/EventGroup.h>
#include <Protocol/DevicePathUtilities.h>
#include <Protocol/EFIScm.h>
#include <Protocol/LoadedImage.h>

#define TEST_KERNEL L"\\EFI\\cepheus-qsee-c0952da\\Image.efi"
#define CEPHEUS_SCM_REVISION 0x00010002ULL

_Static_assert(OFFSET_OF(QCOM_SCM_PROTOCOL, ScmExitBootServicesHandler) == 0x30,
               "SCM callback must match the Cepheus 2412.74 protocol table");

static EFI_GUID loaded_image_guid = EFI_LOADED_IMAGE_PROTOCOL_GUID;
static EFI_GUID device_path_guid = EFI_DEVICE_PATH_PROTOCOL_GUID;
static EFI_GUID utilities_guid = EFI_DEVICE_PATH_UTILITIES_PROTOCOL_GUID;
static struct {
    EFI_DEVICE_PATH_PROTOCOL header;
    CHAR16 path[sizeof(TEST_KERNEL) / sizeof(CHAR16)];
} kernel_node = {
    {MEDIA_DEVICE_PATH, MEDIA_FILEPATH_DP, {sizeof(kernel_node), 0}},
    TEST_KERNEL,
};

static EFI_GUID scm_guid = {0x77ed108d, 0x8524, 0x4b8b,
                           {0x9d, 0x2e, 0x34, 0x98, 0x7a, 0xec, 0xb9, 0xc1}};
static EFI_GUID exit_boot_services_guid = EFI_EVENT_GROUP_EXIT_BOOT_SERVICES;
static CONST CHAR16 trace_arg[] = L" cepheus.scm_trace=";

struct scm_trace {
    UINT64 magic;
    UINT64 calls;
    UINT64 returned;
    UINT64 status;
};

struct scm_handoff {
    QCOM_SCM_PROTOCOL *protocol;
    volatile struct scm_trace *trace;
};

static VOID publish_trace(volatile struct scm_trace *trace)
{
    for (UINTN offset = 0; offset < sizeof(*trace); offset += sizeof(UINT64))
        __asm__ volatile("dc cvac, %0" :: "r"((UINTN)trace + offset) : "memory");
    __asm__ volatile("dsb sy" ::: "memory");
}

static VOID EFIAPI release_firmware_listeners(EFI_EVENT event, VOID *context)
{
    struct scm_handoff *handoff = context;
    volatile struct scm_trace *trace = handoff->trace;

    (VOID)event;
    trace->calls++;
    publish_trace(trace);
    if (trace->calls != 1)
        return;
    trace->status = handoff->protocol->ScmExitBootServicesHandler(handoff->protocol);
    trace->returned = 1;
    publish_trace(trace);
}

static EFI_STATUS extend_load_options(EFI_BOOT_SERVICES *bs,
                                      EFI_LOADED_IMAGE_PROTOCOL *image,
                                      EFI_PHYSICAL_ADDRESS trace_addr,
                                      CHAR16 **options, UINT32 *size)
{
    CONST CHAR16 *old = image->LoadOptions;
    UINTN len = 0, pos;
    EFI_STATUS status;

    if (image->LoadOptionsSize > EFI_PAGE_SIZE)
        return EFI_BAD_BUFFER_SIZE;
    if (old)
        while (len < image->LoadOptionsSize / sizeof(*old) && old[len])
            len++;
    *size = (len + sizeof(trace_arg) / sizeof(*old) + 16) * sizeof(*old);
    status = bs->AllocatePool(EfiLoaderData, *size, (VOID **)options);
    if (EFI_ERROR(status))
        return status;

    for (pos = 0; pos < len; pos++)
        (*options)[pos] = old[pos];
    for (UINTN i = 0; trace_arg[i]; i++)
        (*options)[pos++] = trace_arg[i];
    for (INTN shift = 60; shift >= 0; shift -= 4)
        (*options)[pos++] = L"0123456789abcdef"[(trace_addr >> shift) & 0xf];
    (*options)[pos] = 0;
    return EFI_SUCCESS;
}

// Keep a base relocation in the PE so firmware can load it away from ImageBase.
static EFI_EVENT_NOTIFY volatile notify = release_firmware_listeners;

EFI_STATUS EFIAPI efi_main(EFI_HANDLE image, EFI_SYSTEM_TABLE *table)
{
    EFI_BOOT_SERVICES *bs = table->BootServices;
    EFI_LOADED_IMAGE_PROTOCOL *self, *linux_image;
    EFI_DEVICE_PATH_PROTOCOL *volume, *path;
    EFI_DEVICE_PATH_UTILITIES_PROTOCOL *utils;
    QCOM_SCM_PROTOCOL *scm;
    EFI_HANDLE kernel;
    EFI_EVENT event;
    EFI_STATUS status;
    EFI_PHYSICAL_ADDRESS trace_addr;
    struct scm_handoff handoff;
    CHAR16 *options;
    UINT32 options_size;

    status = bs->LocateProtocol(&scm_guid, NULL, (VOID **)&scm);
    if (EFI_ERROR(status))
        return status;
    if (scm->Revision != CEPHEUS_SCM_REVISION || !scm->ScmExitBootServicesHandler) {
        table->ConOut->OutputString(table->ConOut, L"Cepheus SCM protocol revision unsupported\r\n");
        return EFI_UNSUPPORTED;
    }

    status = bs->HandleProtocol(image, &loaded_image_guid, (VOID **)&self);
    if (EFI_ERROR(status))
        return status;
    status = bs->HandleProtocol(self->DeviceHandle, &device_path_guid, (VOID **)&volume);
    if (EFI_ERROR(status))
        return status;
    status = bs->LocateProtocol(&utilities_guid, NULL, (VOID **)&utils);
    if (EFI_ERROR(status))
        return status;
    path = utils->AppendDeviceNode(volume, &kernel_node.header);
    if (!path)
        return EFI_OUT_OF_RESOURCES;
    status = bs->LoadImage(FALSE, image, path, NULL, 0, &kernel);
    bs->FreePool(path);
    if (EFI_ERROR(status))
        return status;

    status = bs->HandleProtocol(kernel, &loaded_image_guid, (VOID **)&linux_image);
    if (EFI_ERROR(status))
        goto unload;
    status = bs->AllocatePages(AllocateAnyPages, EfiACPIMemoryNVS, 1, &trace_addr);
    if (EFI_ERROR(status))
        goto unload;
    bs->SetMem((VOID *)(UINTN)trace_addr, EFI_PAGE_SIZE, 0);
    handoff.protocol = scm;
    handoff.trace = (volatile struct scm_trace *)(UINTN)trace_addr;
    handoff.trace->magic = 0x31544d4353504543ULL;
    handoff.trace->calls = 0;
    handoff.trace->returned = 0;
    handoff.trace->status = 0;
    publish_trace(handoff.trace);

    status = extend_load_options(bs, self, trace_addr, &options, &options_size);
    if (EFI_ERROR(status))
        goto free_trace;
    status = bs->CreateEventEx(EVT_NOTIFY_SIGNAL, TPL_CALLBACK, notify, &handoff,
                               &exit_boot_services_guid, &event);
    if (!EFI_ERROR(status)) {
        linux_image->LoadOptions = options;
        linux_image->LoadOptionsSize = options_size;
        status = bs->StartImage(kernel, NULL, NULL);
        bs->CloseEvent(event);
    }
    bs->FreePool(options);
free_trace:
    bs->FreePages(trace_addr, 1);
unload:
    bs->UnloadImage(kernel);
    return status;
}
