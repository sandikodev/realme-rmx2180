Google USB Driver r13 (Windows) — canonical copy lives here in the repo.

Why this exists (diagnosed 2026-12-12):
  `adb reboot bootloader` only flashed the orange-state text briefly,
  then the phone booted Android again, and `fastboot devices` was always
  empty. Cause: the Windows host never had a driver for the fastboot
  interface (USB\VID_18D1&PID_4EE0) — Device Manager showed Code 28
  (CM_PROB_FAILED_INSTALL). ADB mode worked because the ADB interface
  driver was installed, but the bootloader/fastboot interface was not,
  so LK and TWRP fastbootd both timed out on the USB handshake and fell
  back to booting the system. android_winusb.inf contains the exact
  match: %SingleBootLoaderInterface% = USB\VID_18D1&PID_4EE0.

Source:
  https://dl.google.com/android/repository/usb_driver_r13-windows.zip
  (zip + extracted usb_driver/ are stored in this folder, gitignored
  except for this README.)

Install (one-time, admin/UAC required). pnputil cannot read the INF
from a UNC/WSL path, so stage it transiently and delete the staging
afterwards; the only permanent host-side trace is the Windows driver
store entry itself (OS driver database, not project storage):

  copy usb_driver folder to %TEMP%\google-usb-driver-tmp
  pnputil /add-driver %TEMP%\google-usb-driver-tmp\android_winusb.inf /install   (elevated)
  Update-PnpDevice -InstanceId 'USB\VID_18D1&PID_4EE0\<serial>' -Confirm:$false
  delete %TEMP%\google-usb-driver-tmp

Verified 2026-12-12 on this host (realme machine): device went from
Error/Code 28 to Status OK, Class AndroidUsbDeviceClass, FriendlyName
"Android Bootloader Interface"; `fastboot devices` then listed the
serial and TWRP fastbootd answered getvar (product RMX2180,
is-userspace yes, unlocked yes).
