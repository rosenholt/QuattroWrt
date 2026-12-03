# RosenMeow для OpenWrt

Готовый комплект **meow-rs + Zashboard + ClashWrt** с установщиком и мастером настройки в LuCI.

## Установка

Выберите один способ:

1. **Автоматически** — команда из [инструкции](https://github.com/rosenholt/RosenMeow#установка).
2. **Вручную через пакет LuCI** — скачайте `.apk` или `.ipk` и откройте **Система → Программное обеспечение → Upload Package**.
3. **Вручную из архива** — скачайте `.tar.gz`, перенесите на роутер и запустите установщик по SSH.

## Что скачивать

| Файл | Для чего |
| --- | --- |
| `install.sh` | Автоматический установщик; запускается на роутере по SSH. |
| `rosenmeow-aarch64_cortex-a53.apk` | Пакет для **apk / OpenWrt 25.12**, ARM64 Cortex-A53, в том числе Cudy TR3000 256MB v1. |
| `rosenmeow-arm_cortex-a7_neon-vfpv4.apk` | Пакет для **apk**, ARM Cortex-A7 NEON/VFPv4. |
| `rosenmeow-x86_64.apk` | Пакет для **apk**, x86-64. |
| `rosenmeow-aarch64_cortex-a53.ipk` | Пакет для **opkg / OpenWrt 24.10**, ARM64 Cortex-A53. |
| `rosenmeow-arm_cortex-a7_neon-vfpv4.ipk` | Пакет для **opkg**, ARM Cortex-A7 NEON/VFPv4. |
| `rosenmeow-x86_64.ipk` | Пакет для **opkg**, x86-64. |
| `rosenmeow-arm64.tar.gz` | Архив для ручной установки по SSH на ARM64. |
| `rosenmeow-armv7.tar.gz` | Архив для ручной установки по SSH на ARMv7 с VFP и hard-float ABI. |
| `rosenmeow-x86_64.tar.gz` | Архив для ручной установки по SSH на x86-64. |
| `rosenmeow-packages.pem` | Публичный ключ: добавьте на роутер **до установки APK** по [инструкции](https://github.com/rosenholt/RosenMeow#2-вручную-через-пакет-luci). В Upload Package выбирайте пакет, не ключ. |
| `SHA256SUMS` | Контрольные суммы скачанных файлов. |
| `Source code (zip / tar.gz)` | Исходники GitHub, не готовый установочный комплект. |

Архитектура пакета должна точно совпадать с выводом `apk --print-arch` или `opkg print-architecture`.

**Для Cudy TR3000 256MB v1 с OpenWrt 25.12:** скачайте `rosenmeow-aarch64_cortex-a53.apk`, `rosenmeow-packages.pem` и `SHA256SUMS`.

## Требования

OpenWrt с LuCI и firewall4, от 256 МБ RAM. Только новая установка, не обновление поверх настроенного прокси. Это приложение, не прошивка.

Пакеты получают системные зависимости из репозиториев вашей прошивки. Для автоматической установки и установки из архива зависимости нужно подготовить заранее — [подробнее](https://github.com/rosenholt/RosenMeow/blob/main/INSTALL.md).

Установка APK через LuCI и запуск мастера подтверждены пользователем на Cudy TR3000 256MB v1 / OpenWrt 25.12.6. Это не проверка всех устройств и сценариев — [результаты проверок](https://github.com/rosenholt/RosenMeow/blob/main/TESTING.md).
