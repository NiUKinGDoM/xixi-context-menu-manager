import os
import sys
import subprocess
import ctypes

SCRIPT_NAME = "ContextMenuManager.ps1"


def is_admin():
    try:
        return ctypes.windll.shell32.IsUserAnAdmin() != 0
    except Exception:
        return False


def resource_path(rel_name):
    if getattr(sys, "frozen", False):
        base = getattr(sys, "_MEIPASS", os.path.dirname(sys.executable))
    else:
        base = r"D:\Desktop"
    return os.path.join(base, rel_name)


def find_script():
    path = resource_path(SCRIPT_NAME)
    if os.path.exists(path):
        return path
    alt = os.path.join(os.path.dirname(os.path.abspath(sys.executable)), SCRIPT_NAME)
    if os.path.exists(alt):
        return alt
    return None


def main():
    frozen = getattr(sys, "frozen", False)

    if frozen and "--admin" in sys.argv and not is_admin():
        ctypes.windll.shell32.ShellExecuteW(
            None, "runas", sys.executable, "--admin", None, 1
        )
        return 0

    ps1 = find_script()
    if not ps1:
        print("找不到 " + SCRIPT_NAME)
        return 1

    ps_exe = os.path.join(
        os.environ.get("SystemRoot", r"C:\Windows"),
        "System32",
        "WindowsPowerShell",
        "v1.0",
        "powershell.exe",
    )
    args = [ps_exe, "-NoProfile", "-ExecutionPolicy", "Bypass", "-STA", "-File", ps1]

    selftest = "--selftest" in sys.argv
    guitest = "--guitest" in sys.argv
    if selftest:
        args.append("-SelfTest")
    elif guitest:
        args.append("-GuiTest")

    env = os.environ.copy()
    env["CTX_MENU_EXE"] = sys.executable
    icon_path = resource_path("XiXiMenuManager.ico")
    if os.path.exists(icon_path):
        env["CTX_MENU_ICON"] = icon_path

    # 只隐藏控制台，不用 STARTUPINFO/SW_HIDE，否则 WinForms 主窗口也会被隐藏
    creation_flags = 0
    if not (selftest or guitest):
        creation_flags = getattr(subprocess, "CREATE_NO_WINDOW", 0x08000000)

    log_dir = os.path.join(
        os.environ.get("LOCALAPPDATA", os.path.expanduser("~")), "ContextMenuManager"
    )
    os.makedirs(log_dir, exist_ok=True)
    log_file = open(os.path.join(log_dir, "launcher.log"), "ab")

    proc = subprocess.Popen(
        args,
        env=env,
        creationflags=creation_flags,
        stdout=log_file,
        stderr=subprocess.STDOUT,
    )
    log_file.close()
    return proc.wait()


if __name__ == "__main__":
    sys.exit(main())
