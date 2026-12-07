QuickBooks 8.1 (Australia) installer helper for Windows 10 / 11
================================================================

Why this is needed
------------------
QuickBooks 8.1 runs on 64-bit Windows, but its installer is a 16-bit program
from 1997, which 64-bit Windows refuses to run ("Unsupported 16-bit
application"). This helper runs the installer through winevdm/otvdm, a free
open-source 16-bit Windows emulator: https://github.com/otya128/winevdm

What it does
------------
  1. Copies the QuickBooks disc (.iso file, CD drive or folder) to C:\QB81
  2. Puts all 17 installer "disks" in one folder so Setup doesn't ask for them,
     and checks them for damage
  3. Installs Microsoft's Visual C++ runtime (x86) if missing (otvdm needs it)
  4. Downloads the latest otvdm from GitHub to C:\otvdm and registers it
  5. Starts QuickBooks Setup

How to use it
-------------
  1. Unzip this folder (right-click > Extract All). Don't run it from inside the zip.
  2. Put the QuickBooks 8.1 disc image (.iso) in the same folder (optional; if you
     don't, you'll be asked to pick it).
  3. Double-click  Install-QB81.cmd
       - If Windows says "Windows protected your PC", click "More info" > "Run anyway".
       - Click "Yes" when asked for administrator permission.
  4. When the QuickBooks Setup window appears:
       - Enter your QuickBooks Licence Key.
       - Install to  C:\QuickBooks  (not under C:\Program Files).
       - If it asks for "Disk 2" or later, browse to C:\QB81\QB8Disks\disk2 (etc).

Other ways to run it (from PowerShell):
  .\Install-QB81.cmd -Source "D:\Downloads\QuickBooks81.iso"
  .\Install-QB81.cmd -Source E:                (a real CD drive)
  .\Install-QB81.cmd -Source "C:\Users\me\Desktop\quickbooks81"   (an unpacked disc)

After installing
----------------
  * BACK UP your company files (.QBW and .QBB) before opening them.
  * If QuickBooks won't start: right-click its shortcut > Properties >
    Compatibility > "Run this program in compatibility mode for:
    Windows XP (Service Pack 3)".
  * If dates show month-first, set Windows' short date format to dd/MM/yyyy.
  * Online banking/registration features from 2001 will not work.

If something goes wrong
-----------------------
  * A log is saved to C:\QB81\install-log.txt. Send it to whoever gave you this.
  * If it says otvdm.exe is missing, Windows Security may have quarantined it
    by mistake: Windows Security > Virus & threat protection > Protection
    history > allow it, then run Install-QB81.cmd again.
  * Running it again is safe; finished steps are skipped.

Removing it later
-----------------
  * C:\QB81 (the copied disc) can be deleted once QuickBooks is installed.
  * otvdm: run C:\otvdm\uninstall.reg, then delete C:\otvdm. Note that
    QuickBooks might use otvdm for a few small 16-bit helper programs, so keep
    it while you use QuickBooks.
