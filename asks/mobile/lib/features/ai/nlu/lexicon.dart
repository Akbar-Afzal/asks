// ASKS — Words the on-device NLU understands (paper Step 7)
// Roman Urdu, Urdu script and English. All keys are lower case.
// To teach the parser a new word, add it here — the parser has no
// word lists of its own.

/// Number words. 100 and 1000 are multipliers ("paanch sau" = 500).
/// "do" is also the verb "give" ("de do"); the parser handles that case.
/// "no"/"nau" clash with English "no", so only "nau" is listed.
const numberWords = <String, double>{
  // Roman Urdu
  'aik': 1, 'ek': 1, 'do': 2, 'teen': 3, 'char': 4, 'chaar': 4,
  'panch': 5, 'paanch': 5, 'chay': 6, 'chhe': 6, 'chhay': 6, 'che': 6,
  'saat': 7, 'aath': 8, 'nau': 9, 'das': 10, 'gyarah': 11, 'barah': 12,
  'baara': 12, 'terah': 13, 'chodah': 14, 'pandrah': 15, 'solah': 16,
  'satrah': 17, 'atharah': 18, 'unnees': 19, 'bees': 20, 'pachees': 25,
  'tees': 30, 'chalees': 40, 'pachaas': 50, 'pachas': 50, 'sattar': 70,
  'assi': 80, 'nabbe': 90, 'sau': 100, 'hazar': 1000, 'hazaar': 1000,
  'aadha': 0.5, 'adha': 0.5, 'dedh': 1.5, 'dhai': 2.5, 'adhai': 2.5,
  // English
  'one': 1, 'two': 2, 'three': 3, 'four': 4, 'five': 5, 'six': 6,
  'seven': 7, 'eight': 8, 'nine': 9, 'ten': 10, 'twelve': 12,
  'twenty': 20, 'thirty': 30, 'forty': 40, 'fifty': 50, 'hundred': 100,
  'thousand': 1000, 'half': 0.5,
  // Urdu script
  'ایک': 1, 'دو': 2, 'تین': 3, 'چار': 4, 'پانچ': 5, 'چھ': 6, 'سات': 7,
  'آٹھ': 8, 'نو': 9, 'دس': 10, 'بارہ': 12, 'بیس': 20, 'پچیس': 25,
  'تیس': 30, 'چالیس': 40, 'پچاس': 50, 'سو': 100, 'ہزار': 1000,
  'آدھا': 0.5, 'ڈیڑھ': 1.5, 'ڈھائی': 2.5,
};

/// Words that mark a number as money: "390 rupay", "Rs 390".
const currencyWords = {
  'rs',
  'rupay',
  'rupaye',
  'rupee',
  'rupees',
  'rupe',
  'rupaiye',
  'pkr',
  'روپے',
  'روپیہ',
  'روپئے',
  'روپیے',
};

/// Unit word -> (app unit, factor). App units are the four New Sale offers.
const unitWords = <String, (String, double)>{
  'kg': ('kg', 1),
  'kgs': ('kg', 1),
  'kilo': ('kg', 1),
  'kilos': ('kg', 1),
  'kilogram': ('kg', 1),
  'کلو': ('kg', 1),
  'g': ('kg', 0.001),
  'gm': ('kg', 0.001),
  'gram': ('kg', 0.001),
  'grams': ('kg', 0.001),
  'گرام': ('kg', 0.001),
  'bottle': ('bottle', 1),
  'bottles': ('bottle', 1),
  'botal': ('bottle', 1),
  'botlen': ('bottle', 1),
  'بوتل': ('bottle', 1),
  'pack': ('pack', 1),
  'packs': ('pack', 1),
  'packet': ('pack', 1),
  'packets': ('pack', 1),
  'paket': ('pack', 1),
  'pkt': ('pack', 1),
  'dabba': ('pack', 1),
  'dabbay': ('pack', 1),
  'ڈبہ': ('pack', 1),
  'ڈبے': ('pack', 1),
  'پیکٹ': ('pack', 1),
  'piece': ('piece', 1),
  'pieces': ('piece', 1),
  'pc': ('piece', 1),
  'pcs': ('piece', 1),
  'adad': ('piece', 1),
  'dana': ('piece', 1),
  'daney': ('piece', 1),
  'عدد': ('piece', 1),
  'دانے': ('piece', 1),
  'dozen': ('piece', 12),
  'darjan': ('piece', 12),
  'درجن': ('piece', 12),
};

/// Common Kiryana items: the name used when the shop has no such product,
/// and the other words for it. A shop product named with any of these
/// words ("Cheeni" or "Sugar") is matched by all of them.
const productWords = <String, List<String>>{
  'Sugar': ['sugar', 'cheeni', 'chini', 'cheni', 'shakar', 'چینی', 'شکر'],
  'Oil': ['oil', 'tel', 'tail', 'تیل'],
  'Ghee': ['ghee', 'ghi', 'گھی'],
  'Milk': ['milk', 'doodh', 'dudh', 'دودھ'],
  'Rice': ['rice', 'chawal', 'chaawal', 'چاول'],
  'Flour': ['flour', 'atta', 'aata', 'آٹا'],
  'Daal': ['daal', 'dal', 'lentils', 'دال'],
  'Tea': ['tea', 'chai', 'chaye', 'patti', 'pati', 'چائے', 'پتی'],
  'Eggs': ['eggs', 'egg', 'anday', 'anda', 'ande', 'انڈے', 'انڈا'],
  'Salt': ['salt', 'namak', 'نمک'],
  'Soap': ['soap', 'sabun', 'صابن'],
  'Biscuit': ['biscuit', 'biscuits', 'biskut', 'بسکٹ'],
};

/// Payment method words (values are the app's method codes).
const methodWords = <String, String>{
  'udhaar': 'udhaar',
  'udhar': 'udhaar',
  'udaar': 'udhaar',
  'credit': 'udhaar',
  'khata': 'udhaar',
  'khate': 'udhaar',
  'ادھار': 'udhaar',
  'ادہار': 'udhaar',
  'cash': 'cash',
  'naqad': 'cash',
  'nakad': 'cash',
  'naqd': 'cash',
  'نقد': 'cash',
  'کیش': 'cash',
  'easypaisa': 'easypaisa',
  'ایزی': 'easypaisa',
  'jazzcash': 'jazzcash',
  'jazz': 'jazzcash',
  'جاز': 'jazzcash',
  'bank': 'bank',
  'transfer': 'bank',
  'بینک': 'bank',
};

/// Expense words -> category (codes of expenseCategories).
/// Transport words win over "kiraya" ("rickshaw ka kiraya" is transport).
const expenseWords = <String, String>{
  'kiraya': 'rent',
  'kiraaya': 'rent',
  'rent': 'rent',
  'کرایہ': 'rent',
  'bijli': 'electricity',
  'bijlee': 'electricity',
  'electricity': 'electricity',
  'بجلی': 'electricity',
  'transport': 'transport',
  'petrol': 'transport',
  'rickshaw': 'transport',
  'riksha': 'transport',
  'bhara': 'transport',
  'bhaara': 'transport',
  'gari': 'transport',
  'gaari': 'transport',
  'delivery': 'transport',
  'پٹرول': 'transport',
  'رکشہ': 'transport',
  'بھاڑا': 'transport',
  'tankhwah': 'wages',
  'tankhwa': 'wages',
  'tankha': 'wages',
  'salary': 'wages',
  'wages': 'wages',
  'mazdoori': 'wages',
  'mazduri': 'wages',
  'تنخواہ': 'wages',
  'مزدوری': 'wages',
  'marammat': 'maintenance',
  'murammat': 'maintenance',
  'repair': 'maintenance',
  'maintenance': 'maintenance',
  'مرمت': 'maintenance',
  'kharcha': 'other',
  'kharch': 'other',
  'expense': 'other',
  'bill': 'other',
  'خرچہ': 'other',
  'خرچ': 'other',
  'بل': 'other',
};

/// "X ne" / "X se" / "from X": X gave money -> a payment.
const payerMarkers = {'ne', 'se', 'نے', 'سے'};

/// "X ko" / "to X": X received goods -> a sale.
const receiverMarkers = {'ko', 'کو'};

/// English markers where the name comes AFTER the word.
const englishNameBefore = {'to': 'ko', 'from': 'ne', 'for': 'ko'};

/// Verbs that mean a customer paid back.
const paymentVerbs = {
  'jama',
  'wapas',
  'wapis',
  'ada',
  'paid',
  'received',
  'mile',
  'mila',
  'lotaye',
  'جمع',
  'واپس',
  'ادا',
  'ملے',
  'لوٹائے',
};

/// Words that split one spoken sentence into item parts.
const separatorWords = {'aur', 'and', 'or', 'اور'};

/// Words that mark the stated total: "total 1000", "kul 1000".
/// Between a price and its unit: "140 ka kilo", "140 per kg", "فی کلو".
const rateWords = {
  'ka', 'ki', 'ke', 'per', 'fi', 'fee', 'har', 'a', 'an', 'each', //
  'کا', 'کی', 'کے', 'فی', 'ہر',
};

const totalWords = {'total', 'kul', 'کل', 'ٹوٹل'};

/// Words that are never a customer name.
const notNames = {
  'main',
  'mein',
  'maine',
  'hum',
  'aap',
  'us',
  'is',
  'unhon',
  'wo',
  'woh',
  'ye',
  'yeh',
  'aaj',
  'kal',
  'saman',
  'samaan',
  'paise',
  'paisay',
  'ka',
  'ki',
  'ke',
  'the',
  'a',
  'an',
  'i',
  'me',
  'my',
  'sale',
  'udhaar',
  'cash',
  'میں',
  'ہم',
  'آپ',
  'اس',
  'وہ',
  'یہ',
  'آج',
  'کل',
  'سامان',
  'پیسے',
};
