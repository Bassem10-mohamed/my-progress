import { initializeApp, cert } from 'firebase-admin/app';
import { getMessaging } from 'firebase-admin/messaging';

const serviceAccountRaw = process.env.FIREBASE_SERVICE_ACCOUNT;
const token = process.env.FCM_DEVICE_TOKEN;

if (!serviceAccountRaw || !token) {
  throw new Error('Missing FIREBASE_SERVICE_ACCOUNT or FCM_DEVICE_TOKEN GitHub secret.');
}

const serviceAccount = JSON.parse(serviceAccountRaw);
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

try {
  const result = await getMessaging().send(message);
  console.log(`Notification sent successfully: ${result}`);
} catch (error) {
  if (error.code === 'messaging/registration-token-not-registered' ||
      error.code === 'messaging/invalid-registration-token') {
    console.error('The saved device token is no longer valid. Re-enable notifications on the phone.');
  }
  throw error;
}
