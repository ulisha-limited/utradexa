// Firebase Cloud Messaging service worker for U-TRADE on the web.
// Shows message notifications while the U-TRADE tab is closed or hidden.
// Web push also needs the VAPID key in lib/core/services/push_messaging.dart.
importScripts('https://www.gstatic.com/firebasejs/11.0.2/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/11.0.2/firebase-messaging-compat.js');

firebase.initializeApp({
  apiKey: 'AIzaSyCJaYfhFEjqclfNhnngr-Ea6KYar0esgVY',
  appId: '1:920098111007:web:2cd234ffd1ac24fed25f2a',
  messagingSenderId: '920098111007',
  projectId: 'utradexa',
  authDomain: 'utradexa.firebaseapp.com',
  storageBucket: 'utradexa.firebasestorage.app',
});

// Notification payloads are displayed by the SDK automatically; opening one
// follows webpush.fcmOptions.link (the conversation) set by the function.
firebase.messaging();
