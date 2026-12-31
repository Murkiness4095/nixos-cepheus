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
static BOOLEAN handed_off;

static VOID EFIAPI release_firmware_listeners(EFI_EVENT event, VOID *context)
{
    QCOM_SCM_PROTOCOL *scm = context;

    (VOID)event;
    if (handed_off)
        return;
    handed_off = TRUE;
    scm->ScmExitBootServicesHandler(scm);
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
    if (!EFI_ERROR(status))
        status = bs->CreateEventEx(EVT_NOTIFY_SIGNAL, TPL_CALLBACK, notify, scm,
                                   &exit_boot_services_guid, &event);
    if (!EFI_ERROR(status)) {
        linux_image->LoadOptions = self->LoadOptions;
        linux_image->LoadOptionsSize = self->LoadOptionsSize;
        status = bs->StartImage(kernel, NULL, NULL);
        bs->CloseEvent(event);
    }
    bs->UnloadImage(kernel);
    return status;
}
