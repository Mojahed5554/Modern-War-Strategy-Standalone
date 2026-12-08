# Android APK عبر GitHub Actions

يحتوي المشروع على Workflow باسم **Android Debug APK** في `.github/workflows/android-debug.yml`. يعمل تلقائيًا عند دفع تغييرات اللعبة إلى `main` أو `development`، ويمكن تشغيله يدويًا من تبويب **Actions** عبر خيار **Run workflow**.

بعد نجاح التشغيل، افتح صفحة التشغيل ثم قسم **Artifacts** ونزّل الملف:

```text
modern-war-strategy-android-debug
└── Modern-War-Strategy-debug.apk
```

هذه APK Debug للتجربة والتثبيت اليدوي على جهاز Android. ليست نسخة Release موقعة للنشر على Google Play. النشر يحتاج keystore Release محفوظًا في GitHub Secrets، ولا ينبغي وضع keystore أو كلمات المرور داخل المستودع.

يستخدم Workflow صورة `barichello/godot-ci:4.7.2` وقالب Godot Android Debug المضمّن فيها، ويشغل Smoke Test قبل التصدير. إعداد Android موجود في `export_presets.cfg` باسم `Android Debug` وبمعرّف حزمة `com.mojahed5554.modernwarstrategy`.

## مصادر الإعداد

- [توثيق Godot 4.7 لتصدير Android](https://docs.godotengine.org/en/4.7/tutorials/export/exporting_for_android.html)
- [Godot CI على GitHub Marketplace](https://github.com/marketplace/actions/godot-ci)
- [مستودع Godot CI وأمثلة التصدير](https://github.com/abarichello/godot-ci)

## Release لاحقًا

قبل إنشاء نسخة Release ينبغي إضافة keystore جديد خارج المستودع، وحفظه كـGitHub Secret أو متغير مشفر، ثم إنشاء Workflow منفصل يستخدم `--export-release`. لا تستخدم APK Debug الحالية للنشر العام أو لمتجر Google Play.
