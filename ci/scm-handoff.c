// SPDX-License-Identifier: MIT
#include <Uefi.h>
#include <Guid/EventGroup.h>
#include <Protocol/DevicePathUtilities.h>
#include <Protocol/EFIScm.h>
#include <Protocol/LoadedImage.h>

#define TEST_KERNEL L"\\EFI\\cepheus-fingerprint-1b5d775\\Image.efi"
#define CEPHEUS_SCM_REVISION 0x00010002ULL
#define SCM_ARMV8_EXIT_RVA 0x3474
#define SCM_ARMV8_DEREGISTER_RVA 0x3394
#define RPMB_LISTENER_ID 0x2000

struct cepheus_scm_armv8 {
    QCOM_SCM_PROTOCOL prefix;
    EFI_STATUS (EFIAPI *deregister)(QCOM_SCM_PROTOCOL *protocol, UINT32 listener);
};

_Static_assert(OFFSET_OF(QCOM_SCM_PROTOCOL, ScmExitBootServicesHandler) == 0x30,
               "SCM exit slot must match the Cepheus 2412.74 protocol table");
_Static_assert(OFFSET_OF(struct cepheus_scm_armv8, deregister) == 0x40,
               "SCM deregistration slot must match the Cepheus 2412.74 ARMv8 table");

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
    struct cepheus_scm_armv8 *scm;
    volatile struct scm_trace *trace;
};

static struct cepheus_scm_armv8 *find_scm_armv8(EFI_BOOT_SERVICES *bs)
{
    EFI_HANDLE handle;
    UINTN size = sizeof(handle), base, offset;
    EFI_LOADED_IMAGE_PROTOCOL *image;
    struct cepheus_scm_armv8 *scm;

    if (bs->LocateHandle(ByProtocol, &scm_guid, NULL, &size, &handle) != EFI_SUCCESS ||
        size != sizeof(handle) ||
        bs->HandleProtocol(handle, &loaded_image_guid, (VOID **)&image) != EFI_SUCCESS ||
        bs->HandleProtocol(handle, &scm_guid, (VOID **)&scm) != EFI_SUCCESS)
        return NULL;

    base = (UINTN)image->ImageBase;
    if ((UINTN)scm < base)
        return NULL;
    offset = (UINTN)scm - base;
    if (image->ImageSize < sizeof(*scm) || offset > image->ImageSize - sizeof(*scm) ||
        image->ImageSize <= SCM_ARMV8_EXIT_RVA || scm->prefix.Revision != CEPHEUS_SCM_REVISION)
        return NULL;

    // The legacy table shares this revision but has no deregistration slot.
    if ((UINTN)scm->prefix.ScmExitBootServicesHandler != base + SCM_ARMV8_EXIT_RVA ||
        (UINTN)scm->deregister != base + SCM_ARMV8_DEREGISTER_RVA)
        return NULL;
    return scm;
}

static VOID publish_trace(volatile struct scm_trace *trace)
{
    for (UINTN offset = 0; offset < sizeof(*trace); offset += sizeof(UINT64))
        __asm__ volatile("dc cvac, %0" :: "r"((UINTN)trace + offset) : "memory");
    __asm__ volatile("dsb sy" ::: "memory");
}

static VOID EFIAPI release_firmware_rpmb(EFI_EVENT event, VOID *context)
{
    struct scm_handoff *handoff = context;
    volatile struct scm_trace *trace = handoff->trace;

    (VOID)event;
    trace->calls++;
    publish_trace(trace);
    if (trace->calls != 1)
        return;
    trace->status = handoff->scm ?
        handoff->scm->deregister(&handoff->scm->prefix, RPMB_LISTENER_ID) : EFI_UNSUPPORTED;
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
static EFI_EVENT_NOTIFY volatile notify = release_firmware_rpmb;

EFI_STATUS EFIAPI efi_main(EFI_HANDLE image, EFI_SYSTEM_TABLE *table)
{
    EFI_BOOT_SERVICES *bs = table->BootServices;
    EFI_LOADED_IMAGE_PROTOCOL *self, *linux_image;
    EFI_DEVICE_PATH_PROTOCOL *volume, *path;
    EFI_DEVICE_PATH_UTILITIES_PROTOCOL *utils;
    EFI_HANDLE kernel;
    EFI_EVENT event;
    EFI_STATUS status;
    EFI_PHYSICAL_ADDRESS trace_addr;
    struct scm_handoff handoff;
    CHAR16 *options;
    UINT32 options_size;

    handoff.scm = find_scm_armv8(bs);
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
    handoff.trace = (volatile struct scm_trace *)(UINTN)trace_addr;
    handoff.trace->magic = 0x32544d4353504543ULL;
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
