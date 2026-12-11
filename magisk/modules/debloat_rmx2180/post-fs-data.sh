#!/system/bin/sh
# NOTE (OOBE-critical, do NOT mask):
#   /my_heytap/priv-app/GoogleRestore (com.google.android.apps.restore) and
#   /my_heytap/priv-app/OobConfig are required by Google Setup Wizard's
#   deferred-setup flow. Masking GoogleRestore makes the wizard crash-loop
#   in ChooseRestoreTokenWrapper ("No restore app to handle cloud restore")
#   and hang on "Getting your phone ready...". Verified 2026-12-11: with
#   these two unmasked, deferred setup completes normally (restore can be
#   skipped via "Can't complete these steps" when no source device exists).
MODDIR=${0%/*}
EMPTY="$MODDIR/empty"
mkdir -p "$EMPTY"
LOG="/data/adb/debloat_rmx2180.log"
echo "[debloat] post-fs-data start $(date)" > "$LOG" 2>/dev/null || LOG=/dev/null
applied=0
skipped_absent=0
skipped_critical=0

# Preload bloatware (/my_preload)
for target in \
  /my_preload/app/Baca_app \
  /my_preload/app/JNT \
  /my_preload/app/facebook-appmanager \
  /my_preload/app/AssistantShell \
  /my_preload/app/GooglePay \
  /my_preload/app/Google_Lens_app \
  /my_preload/app/Photos_app \
  /my_preload/priv-app/facebook-installer \
  /my_preload/priv-app/facebook-services \
  /my_stock/app/AfterSalesService \
  /my_stock/app/AssistantScreen \
  /my_stock/app/ChildrenSpace \
  /my_stock/app/FileManager \
  /my_stock/app/FocusMode \
  /my_stock/app/GameSpace \
  /my_stock/app/HealthCheck \
  /my_stock/app/Karaoke \
  /my_stock/app/KeKePay \
  /my_stock/app/Music \
  /my_stock/app/OpenID \
  /my_stock/app/OppoCompass2 \
  /my_stock/app/OppoOperationManualExp \
  /my_stock/app/OppoPhoneActivation \
  /my_stock/app/OppoQualityProtect \
  /my_stock/app/OppoTZUpdate \
  /my_stock/app/OppoWeather2 \
  /my_stock/app/OppoWeatherService \
  /my_stock/app/PhoneNOAreaInquireProvider \
  /my_stock/app/Pictorial \
  /my_stock/app/RomUpdate \
  /my_stock/app/SceneMode \
  /my_stock/app/SecurePay \
  /my_stock/app/SecurityAnalysis \
  /my_stock/app/SmartDrive \
  /my_stock/app/SmartSideBar \
  /my_stock/app/SystemClone \
  /my_stock/app/WellbeingAssistant \
  /my_stock/app/realmeMovieShot \
  /my_stock/priv-app/HeyCast \
  /my_stock/priv-app/KeKeUserCenter \
  /my_stock/priv-app/MDSService \
  /my_stock/priv-app/NumberRecognition \
  /my_stock/priv-app/OShare \
  /my_stock/priv-app/OpenID \
  /my_stock/priv-app/OppoDCS \
  /my_stock/priv-app/PlayAutoInstallConfig \
  /my_stock/priv-app/SceneService \
  /my_stock/priv-app/VideoGallery \
  /my_heytap/app/ARCore_stub \
  /my_heytap/app/BookmarkProvider \
  /my_heytap/app/CalendarGoogle \
  /my_heytap/app/ChromePartnerProvider \
  /my_heytap/app/EmailPartnerProvider \
  /my_heytap/app/GooglePrintRecommendationService \
  /my_heytap/app/GoogleLocationHistory \
  /my_heytap/app/Keep \
  /my_heytap/app/SoundAmplifier \
  /my_heytap/app/SpeechServicesByGoogle \
  /my_heytap/app/talkback \
  /my_heytap/priv-app/AndroidAutoStub \
  /my_heytap/priv-app/GlobalSearch \
  /my_heytap/priv-app/GoogleFeedback \
  /my_heytap/priv-app/TagGoogle \
  /my_heytap/priv-app/Velvet \
  /my_heytap/priv-app/Wellbeing \
  /my_region/app/Browser \
  /my_region/app/CloudService \
  /my_region/app/GLPictorial_Update \
  /my_region/app/Gamecenter \
  /my_region/priv-app/KeKeMarket \
  /my_region/priv-app/KeKeThemeSpace \
  /system/system_ext/app/CrashBox \
  /system/system_ext/app/DataMigrate \
  /system/system_ext/app/DebugLoggerUI \
  /system/system_ext/app/HealthService \
  /system/system_ext/app/LogKit \
  /system/system_ext/app/NetworkHealthService \
  /system/system_ext/app/OTA \
  /system/system_ext/app/OTrace \
  /system/system_ext/app/OppoMultiApp \
  /system/system_ext/app/PostmanService \
  /system/system_ext/app/SAUHelper \
  /system/system_ext/app/SystemAppUpdateService \
  /system/system_ext/app/WifiBackupAndRestore \
  /system/system_ext/priv-app/DeepThinker \
  /system/app/GnssDebugReport \
  /system/priv-app/VoiceCommand \
  /system/priv-app/VoiceUnlock \
  /product/app/com.google.mainline.telemetry \
  /my_stock/app/MCS \
  /my_stock/priv-app/BlackListApp \
  /my_stock/priv-app/ColorfulEngine \
  /my_stock/app/OpenCapabilityService \
  /system/system_ext/app/OppoEngineerMode \
  /system/system_ext/app/OppoEngineerCamera \
  /system/system_ext/app/OppoEngineerNetwork \
  /my_product/priv-app/MTKFM
do
  case "$target" in
    *priv-app/GoogleRestore*|*priv-app/OobConfig*)
      # Guardrail: never mask OOBE-critical packages, even if a future
      # edit re-adds them to the list above (see header note).
      echo "[debloat] SKIP critical OOBE target (guardrail): $target" >> "$LOG"
      skipped_critical=$((skipped_critical + 1))
      ;;
    *)
      if [ -d "$target" ]; then
        if mount -o bind "$EMPTY" "$target"; then
          applied=$((applied + 1))
        else
          echo "[debloat] MOUNT FAILED: $target" >> "$LOG"
        fi
      else
        skipped_absent=$((skipped_absent + 1))
      fi
      ;;
  esac
done
echo "[debloat] done applied=$applied skipped_absent=$skipped_absent skipped_critical=$skipped_critical $(date)" >> "$LOG"