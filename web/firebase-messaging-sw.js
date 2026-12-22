// Service worker do push (Firebase Cloud Messaging) no navegador.
// Mostra a notificação quando o TAOS está fechado ou em outra aba.
importScripts('https://www.gstatic.com/firebasejs/10.14.1/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/10.14.1/firebase-messaging-compat.js');

firebase.initializeApp({
  apiKey: 'AIzaSyCivcacxMkIVXRi5gSdL1aAOVr5T-huOpQ',
  appId: '1:440920170749:web:85f3d96c6fbd17d2dd1e94',
  messagingSenderId: '440920170749',
  projectId: 'mavis-crm-80885',
  authDomain: 'mavis-crm-80885.firebaseapp.com',
  storageBucket: 'mavis-crm-80885.firebasestorage.app',
});

// Mensagens com "notification" já são exibidas pelo próprio navegador.
firebase.messaging();

self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  event.waitUntil(
    clients.matchAll({ type: 'window', includeUncontrolled: true }).then((list) => {
      for (const c of list) {
        if ('focus' in c) return c.focus();
      }
      return clients.openWindow('/');
    }),
  );
});
