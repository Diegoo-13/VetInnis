@echo off
chcp 65001 >nul
echo === VetInnis: instalando paquetes ===
call flutter pub get
echo === Abriendo en Chrome (pon antes tu URL y llave anon en lib/data/supabase_config.dart) ===
call flutter run -d chrome
pause
