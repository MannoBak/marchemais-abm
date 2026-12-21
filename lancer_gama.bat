@echo off
setlocal
set "GAMA_ROOT=%LOCALAPPDATA%\Programs\Gama"
set "MODEL_FILE=%~dp0gama\models\MarcheMais.gaml"
if not exist "%GAMA_ROOT%\Gama.exe" (
  echo GAMA introuvable dans "%GAMA_ROOT%".
  pause
  exit /b 1
)
start "" /D "%GAMA_ROOT%" "%GAMA_ROOT%\Gama.exe" "%MODEL_FILE%#Principal"
