// ASKS — App language (Settings > Language): English or Urdu for the
// app's screens. Screens write their English text with `.tr`:
//
//     Text('Settings'.tr)
//
// English shows the text as it is; Urdu looks it up below and falls back
// to the English text when a line has no Urdu yet. AppSettings keeps the
// choice; AsksApp turns the whole app right-to-left for Urdu and rebuilds
// every screen when it changes.
//
// The Ask chatbot has its own language (English / Roman Urdu / Urdu) for
// what it hears, writes and speaks; see AppSettings.assistantLanguage.

class AppLang {
  AppLang._();

  /// 'en' or 'ur'.
  static String code = 'en';

  static bool get isUrdu => code == 'ur';
}

extension Tr on String {
  /// This English text in the app's language.
  String get tr => AppLang.isUrdu ? (urduText[this] ?? this) : this;
}

/// English -> Urdu for the app's screens.
const urduText = <String, String>{
  // ---- common
  'Settings': 'ترتیبات',
  'Save': 'محفوظ کریں',
  'Saved': 'محفوظ ہو گیا',
  'Cancel': 'منسوخ',
  'OK': 'ٹھیک ہے',
  'Edit': 'تبدیل کریں',
  'Remove': 'ہٹائیں',
  'Search': 'تلاش',
  'Today': 'آج',
  'Yesterday': 'کل',
  'History': 'تاریخ',
  'Sales': 'فروخت',
  'Sale': 'فروخت',
  'Expenses': 'خرچے',
  'Net profit': 'خالص منافع',
  'Cash': 'نقد',
  'Bank': 'بینک',
  'Easypaisa': 'ایزی پیسہ',
  'JazzCash': 'جاز کیش',
  'Udhaar': 'ادھار',
  'Products': 'اشیاء',
  'Stock': 'اسٹاک',
  'entries': 'اندراجات',
  'Could not export': 'فائل نہیں بن سکی',
  'No app on this phone can open this.':
      'اس فون پر کوئی ایپ یہ نہیں کھول سکتی۔',

  // ---- dashboard
  'Smart Khata': 'اسمارٹ کھاتہ',
  'ASKS Smart Khata': 'ASKS اسمارٹ کھاتہ',
  'Owner': 'مالک',
  'Owner menu': 'مالک کا مینیو',
  'Staff': 'عملہ',
  'Audit Trail': 'آڈٹ ریکارڈ',
  'Logout': 'لاگ آؤٹ',
  'Good morning': 'صبح بخیر',
  'Good afternoon': 'سہ پہر بخیر',
  'Good evening': 'شام بخیر',
  'TODAY': 'آج',
  'Udhaar (new credit)': 'ادھار (نیا)',
  'Add Sale': 'نئی فروخت',
  'Khata': 'کھاتہ',
  'Payment': 'ادائیگی',
  'Inventory': 'اسٹاک',
  'Suppliers': 'سپلائرز',
  'Reports': 'رپورٹس',
  'Speak': 'بولیں',
  'Photo': 'تصویر',
  'Ask': 'پوچھیں',
  'DAY SUMMARY': 'دن کا خلاصہ',
  'Day Summary': 'دن کا خلاصہ',
  'Day Summary: today is closed': 'دن کا خلاصہ: آج کا دن بند ہے',
  'Day closed': 'دن بند ہو گیا',
  'Sale saved': 'فروخت محفوظ ہو گئی',

  // ---- settings
  'Appearance': 'ظاہری شکل',
  'Theme': 'تھیم',
  'Light': 'روشن',
  'Dark': 'گہرا',
  'Text size': 'لکھائی کا سائز',
  'Small': 'چھوٹا',
  'Normal': 'عام',
  'Large': 'بڑا',
  'Extra large': 'بہت بڑا',
  'Language': 'زبان',
  'App language': 'ایپ کی زبان',
  'All screens, buttons and menus': 'تمام اسکرینیں، بٹن اور مینیو',
  'Ask chatbot language': 'Ask چیٹ بوٹ کی زبان',
  'What it hears, writes and speaks': 'جو سنے، لکھے اور بولے',
  'Voice & reminders': 'آواز اور یاد دہانیاں',
  'Speak replies': 'جواب بول کر سنائیں',
  'Phone says back what it understood': 'فون بتاتا ہے کہ اس نے کیا سمجھا',
  'Auto payment reminders': 'ادائیگی کی خودکار یاد دہانی',
  'Send Udhaar reminders to customers when due':
      'وقت پر گاہکوں کو ادھار کی یاد دہانی بھیجیں',
  'Shop': 'دکان',
  'Shop profile': 'دکان کی معلومات',
  'Security': 'حفاظت',
  'Change my PIN': 'میرا پن تبدیل کریں',
  'Backup & Restore': 'بیک اپ اور بحالی',
  'Back up now': 'ابھی بیک اپ کریں',
  'Restore from backup': 'بیک اپ سے بحال کریں',
  'About': 'ایپ کے بارے میں',

  // ---- history
  'Business History': 'کاروبار کی تاریخ',
  '7 days': '7 دن',
  '30 days': '30 دن',
  'This month': 'یہ مہینہ',
  'Last month': 'پچھلا مہینہ',
  'This year': 'یہ سال',
  'Last year': 'پچھلا سال',
  '12 months': '12 مہینے',
  'Pick month / year': 'مہینہ / سال چنیں',
  'Choose': 'چنیں',
  'See history of': 'کس کی تاریخ دیکھیں',
  'Ups and downs': 'اتار چڑھاؤ',
  'Compared with before': 'پہلے سے موازنہ',
  'Smart suggestions': 'مشورے',
  'Top products': 'سب سے زیادہ بکنے والی اشیاء',
  'Product demand': 'اشیاء کی مانگ',
  'Busiest day': 'مصروف ترین دن',
  'Udhaar given': 'دیا گیا ادھار',
  'Average sale': 'اوسط فروخت',
  'Bought from suppliers': 'سپلائرز سے خریدا',

  // ---- day summary
  'Download Day Summary': 'دن کا خلاصہ ڈاؤن لوڈ کریں',
  'Download': 'ڈاؤن لوڈ',
  'Save on phone': 'فون میں محفوظ کریں',
  'Share (WhatsApp, Email...)': 'شیئر کریں (واٹس ایپ، ای میل...)',
  'Save Day Summary': 'دن کا خلاصہ محفوظ کریں',
  'Sales, payments, Udhaar, expenses, cash count, products, stock and suppliers of today.':
      'آج کی فروخت، ادائیگیاں، ادھار، خرچے، نقد گنتی، اشیاء، اسٹاک اور سپلائرز۔',
  'Say the summary': 'خلاصہ سنائیں',
  'Payments': 'ادائیگیاں',
  'New Udhaar': 'نیا ادھار',
  'Items sold': 'بکی ہوئی اشیاء',
  'Count the cash': 'نقد گنیں',
  'Opening cash': 'شروع کا نقد',
  'Expected cash': 'متوقع نقد',
  'Cash + Digital': 'نقد + ڈیجیٹل',
  'VIEW FULL DAY': 'پورا دن دیکھیں',
  'CONFIRM & CLOSE': 'تصدیق کر کے بند کریں',

  // ---- inventory
  'Stock value': 'اسٹاک کی مالیت',
  'Low stock': 'کم اسٹاک',
  'Low Stock': 'کم اسٹاک',
  'Out of stock': 'ختم',
  'Damaged': 'خراب',
  'Expired': 'میعاد ختم',
  'Damaged / Expired': 'خراب / میعاد ختم',
  'Search product': 'چیز تلاش کریں',
  'Add Product': 'نئی چیز',

  // ---- suppliers
  'Add Supplier': 'نیا سپلائر',
  'Edit Supplier': 'سپلائر تبدیل کریں',
  'Edit supplier': 'سپلائر تبدیل کریں',
  'Save Supplier': 'سپلائر محفوظ کریں',
  'Save Changes': 'تبدیلیاں محفوظ کریں',
  'Basic info': 'بنیادی معلومات',
  'Contact': 'رابطہ',
  'More': 'مزید',
  'Supplier name *': 'سپلائر کا نام *',
  'Supplier name': 'سپلائر کا نام',
  'Business / company name': 'کاروبار / کمپنی کا نام',
  'Contact person': 'رابطہ شخص',
  'Phone / WhatsApp number': 'فون / واٹس ایپ نمبر',
  'Phone': 'فون',
  'Email': 'ای میل',
  'Address': 'پتہ',
  'What they supply': 'کیا سپلائی کرتے ہیں',
  'e.g. sugar, flour, oil': 'مثلاً چینی، آٹا، تیل',
  'Notes': 'نوٹس',
  'Example: name@gmail.com': 'مثال: name@gmail.com',
  'Supplier info': 'سپلائر کی معلومات',
  'Call': 'کال کریں',
  'WhatsApp': 'واٹس ایپ',
  'Send email': 'ای میل بھیجیں',
  'Open map': 'نقشہ کھولیں',
  'Add phone, email, address and more': 'فون، ای میل، پتہ وغیرہ شامل کریں',

  // ---- Ask chatbot
  'Speaking...': 'بول رہا ہے...',
  'Stop speaking': 'بولنا بند کریں',
  'Say again': 'دوبارہ سنائیں',
  'Answers spoken': 'جواب بول کر',
  'Answers muted': 'آواز بند',
  'Type your question': 'اپنا سوال لکھیں',
  'Listening... speak now': 'سن رہا ہے... اب بولیں',
  'What can I ask?': 'میں کیا پوچھ سکتا ہوں؟',

  // ---- green cards read aloud (SpeakButton)
  'Read aloud': 'پڑھ کر سنائیں',
  'Total Udhaar': 'کل ادھار',
  'Spent this month': 'اس مہینے کا خرچ',
  'Stock movements': 'اسٹاک کی آمد و رفت',
  'Stock now': 'موجودہ اسٹاک',
  'Expected cash in the drawer': 'گلے میں متوقع نقد',
  'Received today': 'آج وصول ہوا',
  'Total bought': 'کل خریداری',
  'Bought this month': 'اس مہینے کی خریداری',
  'Total Payable': 'کل واجب الادا',
  'Recovered': 'واپس ملا',
  'Counted cash': 'گنا ہوا نقد',
  'Cash in': 'نقد آمد',
  'Digital': 'ڈیجیٹل',
  'Today is closed': 'آج کا دن بند ہے',
  'Customers': 'گاہک',
  'At limit': 'حد پر',
  'Before': 'پہلے',
  'Due now': 'ابھی واجب',
  'Entries': 'اندراجات',
  'Owe money': 'رقم واجب',
  'Per day': 'روزانہ',
  'Price': 'قیمت',
  'Purchases': 'خریداری',
  'Received': 'وصول',
  'Returns': 'واپسی',
  'Udhaar back': 'ادھار واپس',
  'Open the detail of a day': 'کسی دن کی تفصیل کھولیں',
  'Full detail of this period': 'اس عرصے کی پوری تفصیل',
  'Goods bought': 'خریدا گیا مال',
  'Money and returns': 'رقم اور واپسی',
};
