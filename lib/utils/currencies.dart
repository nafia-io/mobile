/// A short, curated list of ISO 4217 codes for the currency picker — the ones
/// Nafia's users are most likely to hold, ordered roughly by that likelihood.
/// The picker also accepts anything the device can format, but this covers the
/// tap-to-choose case without a 150-row list.
const List<(String code, String name)> kCommonCurrencies = [
  ('USD', 'US Dollar'),
  ('GBP', 'British Pound'),
  ('EUR', 'Euro'),
  ('CAD', 'Canadian Dollar'),
  ('AUD', 'Australian Dollar'),
  ('AED', 'UAE Dirham'),
  ('SAR', 'Saudi Riyal'),
  ('PKR', 'Pakistani Rupee'),
  ('INR', 'Indian Rupee'),
  ('BDT', 'Bangladeshi Taka'),
  ('MYR', 'Malaysian Ringgit'),
  ('IDR', 'Indonesian Rupiah'),
  ('TRY', 'Turkish Lira'),
  ('EGP', 'Egyptian Pound'),
  ('NGN', 'Nigerian Naira'),
  ('ZAR', 'South African Rand'),
  ('CHF', 'Swiss Franc'),
  ('JPY', 'Japanese Yen'),
  ('SGD', 'Singapore Dollar'),
  ('QAR', 'Qatari Riyal'),
];
