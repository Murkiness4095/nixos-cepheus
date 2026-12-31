// SPDX-License-Identifier: MIT
#include <Uefi.h>
#include <Guid/EventGroup.h>
#include <Protocol/EFIScm.h>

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
    QCOM_SCM_PROTOCOL *scm;
    EFI_EVENT event;
    EFI_STATUS status;

    (VOID)image;
    status = bs->LocateProtocol(&scm_guid, NULL, (VOID **)&scm);
    if (EFI_ERROR(status))
        return status;
    if (!scm || scm->Revision != QCOM_SCM_PROTOCOL_REVISION || !scm->ScmExitBootServicesHandler)
        return EFI_UNSUPPORTED;

    return bs->CreateEventEx(EVT_NOTIFY_SIGNAL, TPL_CALLBACK, notify, scm,
                             &exit_boot_services_guid, &event);
}
