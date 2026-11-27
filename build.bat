@echo off
setlocal
cd /d "%~dp0"
if not exist "mario.asm" (
    echo ERROR: mario.asm not found.
    exit /b 1
)
nasm -f bin "mario.asm" -o "MARIO.COM"
if errorlevel 1 (
    echo Build failed. Check NASM installation and assembly errors.
    exit /b 1
)
echo Build successful: MARIO.COM
exit /b 0
