// 2>nul||@goto :batch
/*
:batch
@echo off
setlocal
cls

rem ===== PEMASANG: cukup klik dua kali file ini satu kali =====
set "CSC=%WINDIR%\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
if not exist "%CSC%" set "CSC=%WINDIR%\Microsoft.NET\Framework\v4.0.30319\csc.exe"
if not exist "%CSC%" (
    echo GAGAL: compiler C# bawaan Windows tidak ditemukan.
    pause
    exit /b 1
)

set "DEST=%LOCALAPPDATA%\ToggleTaskbar"
if not exist "%DEST%" mkdir "%DEST%"

rem Hentikan versi lama jika sedang berjalan
taskkill /f /im ToggleTaskbar.exe >nul 2>&1
timeout /t 1 /nobreak >nul

echo Membuat program...
"%CSC%" /nologo /target:winexe /out:"%DEST%\ToggleTaskbar.exe" "%~f0"
if errorlevel 1 (
    echo GAGAL: program tidak bisa dibuat. Lihat pesan error di atas.
    pause
    exit /b 1
)

echo Mengatur agar aktif otomatis setiap login...
powershell -NoProfile -Command "$ErrorActionPreference='Stop'; $old=Join-Path ([Environment]::GetFolderPath('Desktop')) 'Toggle Taskbar.lnk'; if (Test-Path $old) { Remove-Item $old }; $w=New-Object -ComObject WScript.Shell; $s=$w.CreateShortcut((Join-Path ([Environment]::GetFolderPath('Startup')) 'Toggle Taskbar.lnk')); $s.TargetPath=Join-Path $env:LOCALAPPDATA 'ToggleTaskbar\ToggleTaskbar.exe'; $s.Save()"
if errorlevel 1 (
    echo GAGAL: tidak bisa mengatur startup.
    pause
    exit /b 1
)

echo Menjalankan program di latar belakang...
start "" "%DEST%\ToggleTaskbar.exe"
timeout /t 2 /nobreak >nul
tasklist /fi "imagename eq ToggleTaskbar.exe" | find /i "ToggleTaskbar.exe" >nul
if errorlevel 1 (
    echo GAGAL: program tidak berjalan. Mungkin diblokir antivirus atau Smart App Control.
    pause
    exit /b 1
)

echo.
echo SELESAI. Jendela ini boleh ditutup.
echo Tekan Alt+X kapan saja untuk mengaktifkan atau menonaktifkan auto-hide taskbar.
pause
exit /b 0
*/

// ===== PROGRAM: berjalan di latar belakang dan menunggu Alt+X =====
using System;
using System.Runtime.InteropServices;
using System.Threading;

class ToggleTaskbar
{
    const uint MOD_ALT = 0x1;
    const uint MOD_NOREPEAT = 0x4000;    // ditahan lama tetap dihitung sekali
    const uint HOTKEY_KEY = 0x58;        // huruf X

    const uint WM_HOTKEY = 0x312;
    const uint ABM_GETSTATE = 0x4;
    const uint ABM_SETSTATE = 0xA;
    const uint ABS_AUTOHIDE = 0x1;
    const uint ABS_ALWAYSONTOP = 0x2;

    [StructLayout(LayoutKind.Sequential)]
    struct RECT
    {
        public int left, top, right, bottom;
    }

    [StructLayout(LayoutKind.Sequential)]
    struct APPBARDATA
    {
        public int cbSize;
        public IntPtr hWnd;
        public uint uCallbackMessage;
        public uint uEdge;
        public RECT rc;
        public IntPtr lParam;
    }

    [StructLayout(LayoutKind.Sequential)]
    struct MSG
    {
        public IntPtr hwnd;
        public uint message;
        public IntPtr wParam;
        public IntPtr lParam;
        public uint time;
        public int ptX, ptY;
    }

    [DllImport("shell32.dll")]
    static extern UIntPtr SHAppBarMessage(uint dwMessage, ref APPBARDATA pData);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    static extern IntPtr FindWindow(string lpClassName, string lpWindowName);

    [DllImport("user32.dll")]
    static extern bool RegisterHotKey(IntPtr hWnd, int id, uint fsModifiers, uint vk);

    [DllImport("user32.dll")]
    static extern int GetMessage(out MSG lpMsg, IntPtr hWnd, uint filterMin, uint filterMax);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    static extern int MessageBox(IntPtr hWnd, string text, string caption, uint type);

    static void Main()
    {
        bool isNew;
        using (Mutex mutex = new Mutex(true, "Local\\ToggleTaskbarHotkey", out isNew))
        {
            if (!isNew) return;              // sudah berjalan

            if (!RegisterHotKey(IntPtr.Zero, 1, MOD_ALT | MOD_NOREPEAT, HOTKEY_KEY))
            {
                MessageBox(IntPtr.Zero, "Alt+X gagal didaftarkan. Kemungkinan sudah dipakai aplikasi lain.",
                           "ToggleTaskbar", 0x30);
                return;
            }

            // Program diam di sini, tidak mengubah apa pun sampai Alt+X ditekan
            MSG msg;
            while (GetMessage(out msg, IntPtr.Zero, 0, 0) > 0)
            {
                if (msg.message == WM_HOTKEY) Toggle();
            }
        }
    }

    static void Toggle()
    {
        APPBARDATA data = new APPBARDATA();
        data.cbSize = Marshal.SizeOf(typeof(APPBARDATA));
        data.hWnd = FindWindow("Shell_TrayWnd", null);   // jendela taskbar
        if (data.hWnd == IntPtr.Zero) return;

        ulong state = SHAppBarMessage(ABM_GETSTATE, ref data).ToUInt64();
        bool hide = (state & ABS_AUTOHIDE) == 0;         // kebalikan status sekarang

        data.lParam = (IntPtr)(int)(hide ? ABS_AUTOHIDE : ABS_ALWAYSONTOP);
        SHAppBarMessage(ABM_SETSTATE, ref data);
    }
}
