// 2>nul||@goto :batch
/*
:batch
@echo off
setlocal
cls

rem ===== INSTALLER =====
set "APP=ToggleTaskbar.exe"
set "DEST=%LOCALAPPDATA%\ToggleTaskbar"
set "EXE=%DEST%\%APP%"

rem Find the C# compiler that ships with Windows
set "CSC=%WINDIR%\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
if not exist "%CSC%" set "CSC=%WINDIR%\Microsoft.NET\Framework\v4.0.30319\csc.exe"
if not exist "%CSC%" (set "MSG=C# compiler not found." & goto :fail)

rem Stop here if the program is already running
tasklist /fi "imagename eq %APP%" | find /i "%APP%" >nul
if not errorlevel 1 (
    echo %APP% is already running. Nothing was changed.
    echo To reinstall, end it in Task Manager, then run this file again.
    pause
    exit /b 0
)

echo Building the program...
if not exist "%DEST%" mkdir "%DEST%"
"%CSC%" /nologo /target:winexe /out:"%EXE%" "%~f0"
if errorlevel 1 (set "MSG=Build failed. See the compiler output above." & goto :fail)

echo Adding it to Windows startup...
powershell -NoProfile -Command "$ErrorActionPreference='Stop'; $link=Join-Path ([Environment]::GetFolderPath('Startup')) 'Toggle Taskbar.lnk'; $s=(New-Object -ComObject WScript.Shell).CreateShortcut($link); $s.TargetPath=$env:EXE; $s.Save()"
if errorlevel 1 (set "MSG=Could not create the startup shortcut." & goto :fail)

echo Starting the program...
start "" "%EXE%"
timeout /t 2 /nobreak >nul
tasklist /fi "imagename eq %APP%" | find /i "%APP%" >nul
if errorlevel 1 (set "MSG=The program is not running. Antivirus or Smart App Control may have blocked it." & goto :fail)

echo.
echo DONE. You can close this window.
echo Press Alt+X to turn taskbar auto-hide on or off.
pause
exit /b 0

:fail
echo FAILED: %MSG%
pause
exit /b 1
*/

// ===== PROGRAM: runs in the background and waits for Alt+X =====
using System;
using System.Runtime.InteropServices;
using System.Threading;

class ToggleTaskbar
{
    // Hotkey
    const uint MOD_ALT = 0x1;
    const uint MOD_NOREPEAT = 0x4000;   // holding the keys counts only once
    const uint VK_X = 0x58;
    const uint WM_HOTKEY = 0x312;

    // Taskbar state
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
        bool isFirstInstance;
        using (Mutex mutex = new Mutex(true, "Local\\ToggleTaskbarHotkey", out isFirstInstance))
        {
            if (!isFirstInstance) return;

            if (!RegisterHotKey(IntPtr.Zero, 1, MOD_ALT | MOD_NOREPEAT, VK_X))
            {
                MessageBox(IntPtr.Zero, "Could not register Alt+X. Another application is probably using it.",
                           "ToggleTaskbar", 0x30);
                return;
            }

            // Wait for the hotkey
            MSG msg;
            while (GetMessage(out msg, IntPtr.Zero, 0, 0) > 0)
            {
                if (msg.message == WM_HOTKEY) ToggleAutoHide();
            }
        }
    }

    static void ToggleAutoHide()
    {
        APPBARDATA data = new APPBARDATA();
        data.cbSize = Marshal.SizeOf(typeof(APPBARDATA));
        data.hWnd = FindWindow("Shell_TrayWnd", null);   // the taskbar window
        if (data.hWnd == IntPtr.Zero) return;

        ulong state = SHAppBarMessage(ABM_GETSTATE, ref data).ToUInt64();
        bool hide = (state & ABS_AUTOHIDE) == 0;         // opposite of the current state

        data.lParam = (IntPtr)(int)(hide ? ABS_AUTOHIDE : ABS_ALWAYSONTOP);
        SHAppBarMessage(ABM_SETSTATE, ref data);
    }
}
