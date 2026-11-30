const CACHE='my-progress-v3';

// Handle notification clicks before loading the Firebase Messaging SDK.
self.addEventListener('notificationclick', event => {
  event.notification.close();
  const targetUrl = new URL('./', self.location).href;
  event.waitUntil((async () => {
    const windows = await self.clients.matchAll({ type: 'window', includeUncontrolled: true });
    for (const client of windows) {
      if ('focus' in client) {
        await client.focus();
        if ('navigate' in client) await client.navigate(targetUrl);
        return;
      }
    }
    if (self.clients.openWindow) await self.clients.openWindow(targetUrl);
  })());
});

importScripts('https://www.gstatic.com/firebasejs/13.0.0/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/13.0.0/firebase-messaging-compat.js');

firebase.initializeApp({
  apiKey: "AIzaSyCkV_pD802fr9XRKHQWRk5jmP-c_C6kRnw",
  authDomain: "my-process-64037.firebaseapp.com",
  projectId: "my-process-64037",
  storageBucket: "my-process-64037.firebasestorage.app",
  messagingSenderId: "214652632189",
  appId: "1:214652632189:web:7f99b1093aab247bf44514"
});

const messaging = firebase.messaging();
messaging.onBackgroundMessage(payload => {
  // FCM automatically displays messages that include a notification payload.
  // For data-only messages, display a notification here.
  if (payload.notification) return;
  const title = payload.data?.title || 'My Progress 🚀';
  const options = {
    body: payload.data?.body || 'عندك تذكير جديد. افتح التطبيق لمتابعة تقدمك.',
    icon: './icons/icon.svg',
    badge: './icons/icon.svg',
    data: { url: './' }
  };
  self.registration.showNotification(title, options);
});

const ASSETS=['./','./index.html','./manifest.webmanifest','./icons/icon.svg'];
self.addEventListener('install',event=>{event.waitUntil(caches.open(CACHE).then(c=>c.addAll(ASSETS)));self.skipWaiting()});
self.addEventListener('activate',event=>{event.waitUntil(caches.keys().then(keys=>Promise.all(keys.filter(k=>k.startsWith('my-progress-')&&k!==CACHE).map(k=>caches.delete(k)))));self.clients.claim()});
self.addEventListener('fetch', event => {
  if (event.request.method !== 'GET') return;
  event.respondWith(
    caches.match(event.request).then(cached => {
      if (cached) return cached;
      return fetch(event.request).then(response => {
        if (response.ok) {
          const copy = response.clone();
          caches.open(CACHE).then(cache => cache.put(event.request, copy));
        }
        return response;
      }).catch(() => caches.match('./index.html'));
    })
  );
});
