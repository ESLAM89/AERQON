# بوابة التوقيع والإرسال للفاتورة الإلكترونية (AERQON ETA Gateway)

خدمة صغيرة تعمل على **جهاز الشركة المركّب عليه توكن الختم الإلكتروني**. تستقبل الفاتورة من تطبيق AERQON،
توقّعها بصيغة **CAdES-BES** المطلوبة من مصلحة الضرائب، ترسلها للمنظومة، وترجع رقم المستند (UUID) للتطبيق.

```
تطبيق AERQON ──HTTPS──> البوابة (جهاز الشركة + التوكن) ──> منظومة الفاتورة الإلكترونية ETA
```

## لماذا جهاز الشركة؟
المفتاح الخاص للختم الإلكتروني محفوظ داخل التوكن ولا يمكن نسخه، لذلك يتم التوقيع على الجهاز الموصّل به التوكن.
البوابة لا تحتاج مفتاح إدارة Firebase: تتحقق من دخول المستخدم بمفاتيح Google العامة، وتقرأ عضويته في الشركة
بصلاحياته هو فقط، وتقبل المدير والمحاسب فقط.

## المتطلبات
* جهاز ويندوز 10/11 (أو لينكس) يعمل أثناء ساعات العمل، والتوكن موصّل به وتعريفه مثبت.
* Node.js 20 أو أحدث: https://nodejs.org
* أدوات البناء لتثبيت حزمة التوكن: على ويندوز `Visual Studio Build Tools` (خيار Desktop development with C++).
* من بوابة المنظومة (invoicing.eta.gov.eg): **تسجيل نظام ERP** للحصول على Client ID و Client Secret
  (بيانات منفصلة للبيئة التجريبية preprod وللإنتاج).

## التثبيت
```powershell
cd gateway
npm install            # يثبت pkcs11js للتعامل مع التوكن
copy .env.example .env # ثم املأ القيم
npm run list-token     # يعرض الشهادات الموجودة على التوكن (تأكد من الرقم السري أولاً)
npm run check          # يتحقق من الإعدادات والشهادة ويسجل الدخول للمنظومة
npm start
```
> تنبيه: تكرار إدخال رقم سري خاطئ للتوكن يقفله. اكتب `PKCS11_PIN` بعناية.

## إتاحتها للتطبيق عبر HTTPS (نفق Cloudflare، مجاني وبدون فتح منافذ في الراوتر)
```powershell
winget install Cloudflare.cloudflared
cloudflared tunnel login
cloudflared tunnel create aerqon-eta
cloudflared tunnel route dns aerqon-eta eta.your-domain.com
cloudflared tunnel run --url http://127.0.0.1:8787 aerqon-eta
```
ثم في التطبيق: **بيانات الشركة والضرائب ← رابط بوابة التوقيع** = `https://eta.your-domain.com` ← **اختبار الاتصال بالبوابة**.

## تشغيلها كخدمة ويندوز (تبدأ تلقائياً مع الجهاز)
باستخدام [NSSM](https://nssm.cc):
```powershell
nssm install AERQON-ETA "C:\Program Files\nodejs\node.exe" "C:\aerqon\gateway\src\server.js"
nssm set AERQON-ETA AppDirectory C:\aerqon\gateway
nssm start AERQON-ETA
```
(وثبّت `cloudflared service install` بنفس الطريقة لتشغيل النفق كخدمة.)

## التجربة بدون توكن (البيئة التجريبية فقط)
صدّر الشهادة التجريبية من ملف `.pfx` ثم استخدم `SIGNER=pem`:
```bash
openssl pkcs12 -in seal.pfx -nocerts -nodes -out key.pem
openssl pkcs12 -in seal.pfx -clcerts -nokeys -out cert.pem
```

## واجهة البوابة (يستخدمها التطبيق تلقائياً)
| الطلب | الوصف |
|---|---|
| `POST /documents` | `{tenantId, invoiceId, environment, hash, document}` ← توقيع وإرسال، يرجع `{submissionId, uuid, longId, status}` |
| `GET /documents/{uuid}?tenantId=` | الحالة الحالية في المنظومة: `submitted / valid / invalid / cancelled / rejected` مع أسباب الرفض |
| `POST /documents/{uuid}/cancel` | `{tenantId, reason}` إلغاء المستند من المنظومة |
| `GET /health` | بيانات الشهادة والبيئة والشركات المسموح بها |

كل الطلبات (عدا health) تتطلب `Authorization: Bearer <Firebase ID token>` لمستخدم نشط بوظيفة مدير أو محاسب.

## الحماية
* بصمة المستند يحسبها التطبيق والبوابة بنفس الطريقة؛ أي اختلاف يرفض التوقيع.
* البوابة ترفض توقيع مستند برقم تسجيل ضريبي غير `ETA_TAXPAYER_ID`.
* إعادة إرسال نفس الفاتورة بنفس المحتوى لا تكرر الإرسال (`data/submissions.json`).
* سجل كامل للعمليات في `data/audit.log`.
* الرقم السري للتوكن وبيانات المنظومة في `.env` على الجهاز فقط.

## الاختبارات
`npm test` : مطابقة التسلسل مع التطبيق حرفياً، التحقق من التوقيع بـ OpenSSL (RSA و EC)، التوقيع عبر PKCS#11
(SoftHSM إن كان مثبتاً)، ورحلة كاملة مع منظومة ومستخدمين وهميين (القبول، الرفض، الصلاحيات، التكرار، الإلغاء).

## ما يحتاج تأكيداً على المنظومة الحقيقية
تم بناء التوقيع والإرسال طبقاً لمواصفات المنظومة (SDK) وتم التحقق من صحة التوقيع تشفيرياً، لكن لم يُرسل مستند فعلي
للمنظومة من هنا (يحتاج بيانات ERP وتوكن الشركة). ابدأ بالبيئة التجريبية `ETA_ENV=preprod` وأرسل فاتورة واحدة،
وإن ظهر خطأ توقيع (مثل 4043) أرسل لنا نص الخطأ من `data/audit.log`.
