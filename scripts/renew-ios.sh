#!/usr/bin/env bash
set -euo pipefail

# ANSI цвета для красивого вывода в Терминале
BOLD='\033[1m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

echo ""
echo -e "${BOLD}${BLUE}=====================================================${NC}"
echo -e "${BOLD}${BLUE}   🎵 ScoreFinder: Продление приложения на iPhone    ${NC}"
echo -e "${BOLD}${BLUE}=====================================================${NC}"
echo ""

# 1. Проверка окружения Xcode
if [ -d "/Applications/Xcode.app/Contents/Developer" ]; then
    export DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer"
fi

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

# 2. Поиск подключенного физического iPhone
echo -e "${BOLD}🔍 Поиск подключенного iPhone...${NC}"
DEVICE_ID=""
DEVICE_NAME=""
TRANSPORT=""

# Временный файл для JSON-отчета
TEMP_DEVICES_JSON="$(mktemp -t scorefinder_devices).json"
/usr/bin/xcrun devicectl list devices --json-output "$TEMP_DEVICES_JSON" >/dev/null 2>&1 || true

if [ -f "$TEMP_DEVICES_JSON" ]; then
    DEVICE_INFO="$(python3 -c '
import json, sys
try:
    with open("'"$TEMP_DEVICES_JSON"'") as f:
        data = json.load(f)
    for d in data.get("result", {}).get("devices", []):
        reality = d.get("hardwareProperties", {}).get("reality")
        state = d.get("deviceProperties", {}).get("bootState") or d.get("connectionProperties", {}).get("state")
        # Ищем физическое подключенное устройство
        if reality == "physical":
            udid = d.get("hardwareProperties", {}).get("udid") or d.get("identifier")
            name = d.get("deviceProperties", {}).get("name", "iPhone")
            transport = d.get("connectionProperties", {}).get("transportType", "unknown")
            print(f"{udid}|{name}|{transport}")
            sys.exit(0)
except Exception:
    pass
' || true)"
    rm -f "$TEMP_DEVICES_JSON"
fi

if [ -n "$DEVICE_INFO" ]; then
    DEVICE_ID="$(echo "$DEVICE_INFO" | cut -d'|' -f1)"
    DEVICE_NAME="$(echo "$DEVICE_INFO" | cut -d'|' -f2)"
    TRANSPORT="$(echo "$DEVICE_INFO" | cut -d'|' -f3)"
else
    # Резервный UDID iPhone 15 пользователя
    DEVICE_ID="00008120-001A69CE34C2601E"
    DEVICE_NAME="iPhone (Andry)"
    TRANSPORT="default"
fi

echo -e "   Устройство: ${GREEN}${DEVICE_NAME}${NC} (UDID: ${DEVICE_ID})"
if [ "$TRANSPORT" = "wired" ]; then
    echo -e "   Соединение: ${GREEN}По кабелю (USB/Type-C)${NC}"
elif [ "$TRANSPORT" = "network" ] || [ "$TRANSPORT" = "wifi" ]; then
    echo -e "   Соединение: ${GREEN}По беспроводной сети (Wi-Fi)${NC}"
else
    echo -e "   Соединение: ${GREEN}Подключено${NC}"
fi
echo ""

# 3. Сборка приложения в Release-режиме
BUILD_DIR="$ROOT_DIR/build/DerivedData"
APP_PATH="$BUILD_DIR/Build/Products/Release-iphoneos/ScoreFinder.app"

echo -e "${BOLD}🔨 Сборка и подпись ScoreFinder (Release)...${NC}"
xcodebuild \
  -project "$ROOT_DIR/ScoreFinder.xcodeproj" \
  -scheme "ScoreFinder-iOS" \
  -destination "id=$DEVICE_ID" \
  -configuration Release \
  -derivedDataPath "$BUILD_DIR" \
  -quiet \
  build

if [ ! -d "$APP_PATH" ]; then
    echo -e "${RED}❌ Ошибка: собранный бандл $APP_PATH не найден!${NC}" >&2
    exit 1
fi

echo -e "   ${GREEN}✓ Сборка успешно завершена${NC}"
echo ""

# 4. Установка на iPhone
echo -e "${BOLD}📲 Установка и обновление сертификата на iPhone...${NC}"
INSTALL_OUTPUT="$(/usr/bin/xcrun devicectl device install app --device "$DEVICE_ID" "$APP_PATH" 2>&1)"

if echo "$INSTALL_OUTPUT" | grep -q "App installed"; then
    echo -e "   ${GREEN}✓ Приложение обновлено на устройстве!${NC}"
    echo ""
    echo -e "${BOLD}${GREEN}=====================================================${NC}"
    echo -e "${BOLD}${GREEN}  ✅ Готово! ScoreFinder продлен еще на 7 дней.       ${NC}"
    echo -e "${BOLD}${GREEN}  Все ваши ноты, база и настройки сохранены!          ${NC}"
    echo -e "${BOLD}${GREEN}=====================================================${NC}"
    echo ""

    # Отправка системного уведомления macOS
    osascript -e 'display notification "ScoreFinder успешно продлен на 7 дней! База и настройки сохранены." with title "ScoreFinder iOS" sound name "Glass"' 2>/dev/null || true
else
    echo -e "${RED}❌ Ошибка при установке:${NC}"
    echo "$INSTALL_OUTPUT"
    echo ""
    echo -e "${YELLOW}Подсказка:${NC} Убедитесь, что экран iPhone разблокирован и на телефоне разрешено сопряжение с этим Mac."
    exit 1
fi
