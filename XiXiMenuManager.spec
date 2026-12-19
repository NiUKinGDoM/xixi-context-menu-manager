# -*- mode: python ; coding: utf-8 -*-


a = Analysis(
    ['C:/Users/61433/WorkBuddy/2026-12-20-03-20-19/launcher.py'],
    pathex=[],
    binaries=[],
    datas=[('C:/Users/61433/WorkBuddy/2026-12-20-03-20-19/ContextMenuManager.ps1', '.'), ('C:/Users/61433/WorkBuddy/2026-12-20-03-20-19/XiXiMenuManager.ico', '.')],
    hiddenimports=[],
    hookspath=[],
    hooksconfig={},
    runtime_hooks=[],
    excludes=[],
    noarchive=False,
    optimize=0,
)
pyz = PYZ(a.pure)

exe = EXE(
    pyz,
    a.scripts,
    a.binaries,
    a.datas,
    [],
    name='XiXiMenuManager',
    debug=False,
    bootloader_ignore_signals=False,
    strip=False,
    upx=True,
    upx_exclude=[],
    runtime_tmpdir=None,
    console=False,
    disable_windowed_traceback=False,
    argv_emulation=False,
    target_arch=None,
    codesign_identity=None,
    entitlements_file=None,
    uac_admin=True,
    icon=['C:/Users/61433/WorkBuddy/2026-12-20-03-20-19/XiXiMenuManager.ico'],
)
