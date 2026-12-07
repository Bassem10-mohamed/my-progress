import { initializeApp, cert } from 'firebase-admin/app';
import { getMessaging } from 'firebase-admin/messaging';

const serviceAccountRaw = process.env.FIREBASE_SERVICE_ACCOUNT;
const token = process.env.FCM_DEVICE_TOKEN;

if (!serviceAccountRaw || !token) {
  console.error('Missing FIREBASE_SERVICE_ACCOUNT or FCM_DEVICE_TOKEN GitHub secret.');
  process.exit(1);
}

let serviceAccount;
try {
  serviceAccount = JSON.parse(serviceAccountRaw);
} catch {
  console.error('FIREBASE_SERVICE_ACCOUNT is not valid JSON. Re-copy the service-account JSON into the GitHub secret.');
  process.exit(1);
}

try {
  initializeApp({ credential: cert(serviceAccount) });

  const now = new Date();
  const weekday = new Intl.DateTimeFormat('en-US', {
    timeZone: 'Asia/Riyadh',
    weekday: 'long'
  }).format(now);
  const date = new Intl.DateTimeFormat('ar-SA', {
    timeZone: 'Asia/Riyadh',
    dateStyle: 'full'
  }).format(now);

  const isFriday = weekday === 'Friday';
  const message = {
    token,
    notification: {
      title: isFriday ? '📊 تقرير أسبوعك جاهز للمراجعة' : '🚀 وقت متابعة تقدمك',
      body: isFriday
        ? 'خد دقائق لمراجعة إنجازات الأسبوع وتحديد هدفك للأسبوع القادم.'
        : 'خطوة صغيرة النهارده تقرّبك من هدفك. سجّل نشاطك في My Progress 💪'
    },
    data: {
      title: isFriday ? 'تقرير الأسبوع' : 'تذكير يومي',
      body: isFriday
        ? 'راجع سجل الأسبوع داخل التطبيق.'
        : 'افتح My Progress وسجّل نشاط اليوم.',
      date,
      url: 'https://bassem10-mohamed.github.io/my-progress/'
    },
    webpush: {
      fcmOptions: {
        link: 'https://bassem10-mohamed.github.io/my-progress/'
      }
    }
  };

  const result = await getMessaging().send(message);
  console.log(`Notification sent successfully: ${result}`);
} catch (error) {
  const code = error?.code || 'unknown';

  if (
    code === 'messaging/registration-token-not-registered' ||
    code === 'messaging/invalid-registration-token'
  ) {
    console.error('FCM_TOKEN_EXPIRED: Firebase no longer recognizes the saved device token.');
    console.error('On your phone, open My Progress and press "تفعيل الإشعارات" again.');
    console.error('Then press "نسخ رمز ربط هذا الجهاز" and replace the GitHub Actions secret FCM_DEVICE_TOKEN with the new token.');
    console.error('Do not change FIREBASE_SERVICE_ACCOUNT; this error is about the phone token, not the service-account credentials.');
  } else if (code === 'messaging/invalid-argument') {
    console.error('FCM_INVALID_ARGUMENT: Check that FCM_DEVICE_TOKEN contains only the raw token, without quotes or spaces.');
  } else {
    console.error(`Notification failed (\${code}): ${error?.message || 'Unknown Firebase error'}`);
  }

  // Keep the workflow visibly failed: a rejected notification must never look successful.
  process.exitCode = 1;
}
