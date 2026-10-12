import '../utils/asset_url.dart';
/// The first calendar year the app issued receipts in — the earliest year the receipts screen offers.
const int kFirstReceiptYear = 2026;

/// Whether a charity gives donors a tax receipt, and under which country's rules.
///
/// Every charity carries one: an unavailable charity still names its country, so the app can say
/// "no tax receipt" as plainly as it says "tax receipt" and always for the right place.
class TaxReceiptInfo {
  final bool available;

  /// `CA` or `US` — the country whose tax rules the receipt follows.
  final String country;

  /// `CRA` or `IRS`.
  final String authority;
  final String? registrationNumber;

  const TaxReceiptInfo({
    required this.available,
    required this.country,
    required this.authority,
    this.registrationNumber,
  });

  factory TaxReceiptInfo.fromJson(Map<String, dynamic> json) {
    final country = (json['country'] as String? ?? 'US').toUpperCase();
    return TaxReceiptInfo(
      available: json['available'] as bool? ?? false,
      country: country,
      authority: json['authority'] as String? ?? (country == 'CA' ? 'CRA' : 'IRS'),
      registrationNumber: json['registrationNumber'] as String?,
    );
  }

  bool get isCanada => country == 'CA';

  String get countryName => countryNameFor(country);

  /// "Canada Revenue Agency" / "IRS".
  String get authorityName => isCanada ? 'Canada Revenue Agency' : 'IRS';

  /// What the donor is told they get: "Official CRA receipt" / "IRS-ready receipt".
  String get receiptKind => isCanada ? 'Official CRA donation receipt' : 'IRS donation receipt';

  static String countryNameFor(String code) => switch (code.toUpperCase()) {
    'CA' => 'Canada',
    'US' => 'United States',
    _ => code,
  };
}

enum TaxReceiptSource {
  manual,
  recurring,
  roundUp;

  static TaxReceiptSource fromJson(String? value) => switch (value) {
    'RECURRING' => TaxReceiptSource.recurring,
    'ROUND_UP' => TaxReceiptSource.roundUp,
    _ => TaxReceiptSource.manual,
  };

  String get label => switch (this) {
    TaxReceiptSource.manual => 'One-time gift',
    TaxReceiptSource.recurring => 'Recurring gift',
    TaxReceiptSource.roundUp => 'Round-up',
  };
}

/// One issued receipt, as the list shows it. The file itself is fetched on demand.
class TaxReceipt {
  final String id;
  final String serial;
  final int charityOrganizationId;
  final String charityName;
  final String? logoUrl;
  final String country;
  final String authority;
  final TaxReceiptSource source;
  final bool cancelled;

  /// `REFUNDED` | `DISPUTE_LOST`, set with [cancelled].
  final String? cancelReason;
  final String? fundLabel;
  final DateTime giftDate;
  final DateTime issuedAt;
  final String currency;

  /// The eligible amount, in [currency]'s minor units.
  final int amountMinor;

  /// False while the PDF is still being prepared.
  final bool ready;

  const TaxReceipt({
    required this.id,
    required this.serial,
    required this.charityOrganizationId,
    required this.charityName,
    this.logoUrl,
    required this.country,
    required this.authority,
    required this.source,
    this.cancelled = false,
    this.cancelReason,
    this.fundLabel,
    required this.giftDate,
    required this.issuedAt,
    required this.currency,
    required this.amountMinor,
    this.ready = true,
  });

  factory TaxReceipt.fromJson(Map<String, dynamic> json) {
    final gift = (json['giftDate'] as String).split('-').map(int.parse).toList();
    return TaxReceipt(
      id: json['id'] as String,
      serial: json['serial'] as String,
      charityOrganizationId: (json['charityOrganizationId'] as num).toInt(),
      charityName: json['charityName'] as String,
      logoUrl: resolveAssetUrl(json['logoUrl'] as String?),
      country: (json['country'] as String).toUpperCase(),
      authority: json['authority'] as String? ?? 'IRS',
      source: TaxReceiptSource.fromJson(json['source'] as String?),
      cancelled: json['status'] == 'CANCELLED',
      cancelReason: json['cancelReason'] as String?,
      fundLabel: json['fundLabel'] as String?,
      // A calendar date, not an instant: no zone shift can move it to another day.
      giftDate: DateTime(gift[0], gift[1], gift[2]),
      issuedAt: DateTime.fromMillisecondsSinceEpoch((json['issuedAt'] as num).toInt()),
      currency: json['currency'] as String,
      amountMinor: (json['amountMinor'] as num).toInt(),
      ready: json['ready'] as bool? ?? true,
    );
  }

  TaxReceiptInfo get info => TaxReceiptInfo(available: true, country: country, authority: authority);

  /// Why a cancelled receipt can't be used, in the words the donor sees.
  String get cancelledExplanation => cancelReason == 'DISPUTE_LOST'
      ? 'The payment was reversed by your card issuer, so this receipt is cancelled and can’t be used for taxes.'
      : 'This gift was refunded, so this receipt is cancelled and can’t be used for taxes.';
}

/// What was receipted in one country and currency in the chosen year.
class TaxReceiptTotal {
  final String country;
  final String currency;
  final int amountMinor;
  final int count;

  const TaxReceiptTotal({
    required this.country,
    required this.currency,
    required this.amountMinor,
    required this.count,
  });

  factory TaxReceiptTotal.fromJson(Map<String, dynamic> json) => TaxReceiptTotal(
    country: (json['country'] as String).toUpperCase(),
    currency: json['currency'] as String,
    amountMinor: (json['amountMinor'] as num).toInt(),
    count: (json['count'] as num).toInt(),
  );
}

class TaxReceiptsPage {
  final int year;
  final List<int> years;
  final List<TaxReceiptTotal> totals;
  final List<TaxReceipt> receipts;

  /// False = the donor has not yet given the legal name and address a receipt carries.
  final bool donorProfileComplete;

  /// Gifts that earned a receipt which is still waiting on something.
  final int pendingCount;

  const TaxReceiptsPage({
    required this.year,
    required this.years,
    required this.totals,
    required this.receipts,
    required this.donorProfileComplete,
    required this.pendingCount,
  });

  factory TaxReceiptsPage.fromJson(Map<String, dynamic> json) => TaxReceiptsPage(
    year: (json['year'] as num).toInt(),
    years: (json['years'] as List<dynamic>? ?? const []).map((e) => (e as num).toInt()).toList(),
    totals: (json['totals'] as List<dynamic>? ?? const [])
        .map((e) => TaxReceiptTotal.fromJson(e as Map<String, dynamic>))
        .toList(),
    receipts: (json['receipts'] as List<dynamic>? ?? const [])
        .map((e) => TaxReceipt.fromJson(e as Map<String, dynamic>))
        .toList(),
    donorProfileComplete: json['donorProfileComplete'] as bool? ?? false,
    pendingCount: (json['pendingCount'] as num?)?.toInt() ?? 0,
  );
}

/// A short-lived link to one receipt's PDF.
class TaxReceiptDownload {
  final String url;
  final DateTime expiresAt;
  final String filename;

  const TaxReceiptDownload({required this.url, required this.expiresAt, required this.filename});

  factory TaxReceiptDownload.fromJson(Map<String, dynamic> json) => TaxReceiptDownload(
    url: json['url'] as String,
    expiresAt: DateTime.fromMillisecondsSinceEpoch((json['expiresAt'] as num).toInt()),
    filename: json['filename'] as String,
  );
}

// ── The donor's legal name and mailing address ───────────────────────────────

class DonorProfile {
  final String firstName;
  final String? middleInitial;
  final String lastName;
  final String addressLine1;
  final String? addressLine2;
  final String city;
  final String region;
  final String postalCode;
  final String country;

  const DonorProfile({
    required this.firstName,
    this.middleInitial,
    required this.lastName,
    required this.addressLine1,
    this.addressLine2,
    required this.city,
    required this.region,
    required this.postalCode,
    required this.country,
  });

  factory DonorProfile.fromJson(Map<String, dynamic> json) => DonorProfile(
    firstName: json['firstName'] as String,
    middleInitial: json['middleInitial'] as String?,
    lastName: json['lastName'] as String,
    addressLine1: json['addressLine1'] as String,
    addressLine2: json['addressLine2'] as String?,
    city: json['city'] as String,
    region: json['region'] as String,
    postalCode: json['postalCode'] as String,
    country: (json['country'] as String).toUpperCase(),
  );

  /// "Aisha K. Rahman".
  String get fullName {
    final initial = middleInitial?.trim();
    return [firstName, if (initial != null && initial.isNotEmpty) '${initial.toUpperCase()}.', lastName].join(' ');
  }

  /// "20 Bay Street, Unit 1204"
  String get streetLine =>
      [addressLine1, if (addressLine2 != null && addressLine2!.trim().isNotEmpty) addressLine2!].join(', ');

  /// "Toronto, ON M5J 2N8"
  String get cityLine => '$city, $region $postalCode';
}

/// `GET /donor-profile`: the saved profile, or what to suggest while there is none.
class DonorProfileResponse {
  final bool complete;
  final DonorProfile? profile;
  final String? suggestedFirstName;
  final String? suggestedLastName;

  /// False when the server has no address lookup: the form is then opened directly, typed in.
  final bool addressSearch;

  const DonorProfileResponse({
    required this.complete,
    this.profile,
    this.suggestedFirstName,
    this.suggestedLastName,
    this.addressSearch = true,
  });

  factory DonorProfileResponse.fromJson(Map<String, dynamic> json) {
    final p = json['profile'];
    return DonorProfileResponse(
      complete: json['complete'] as bool? ?? p != null,
      profile: p == null ? null : DonorProfile.fromJson(p as Map<String, dynamic>),
      suggestedFirstName: json['suggestedFirstName'] as String?,
      suggestedLastName: json['suggestedLastName'] as String?,
      addressSearch: json['addressSearch'] as bool? ?? true,
    );
  }
}

/// One line in the "start typing your address" list.
class AddressSuggestion {
  final String id;
  final String primary;
  final String secondary;

  const AddressSuggestion({required this.id, required this.primary, required this.secondary});

  factory AddressSuggestion.fromJson(Map<String, dynamic> json) => AddressSuggestion(
    id: json['id'] as String,
    primary: json['primary'] as String,
    secondary: json['secondary'] as String? ?? '',
  );
}

/// A structured postal address, as picked or as the server tidied it.
class PostalAddress {
  final String addressLine1;
  final String? addressLine2;
  final String city;
  final String region;
  final String postalCode;
  final String country;
  final String? placeId;

  const PostalAddress({
    required this.addressLine1,
    this.addressLine2,
    required this.city,
    required this.region,
    required this.postalCode,
    required this.country,
    this.placeId,
  });

  factory PostalAddress.fromJson(Map<String, dynamic> json) => PostalAddress(
    addressLine1: json['addressLine1'] as String,
    addressLine2: json['addressLine2'] as String?,
    city: json['city'] as String,
    region: json['region'] as String,
    postalCode: json['postalCode'] as String,
    country: (json['country'] as String).toUpperCase(),
    placeId: json['placeId'] as String?,
  );

  PostalAddress copyWith({String? addressLine1, String? addressLine2, bool clearLine2 = false}) => PostalAddress(
    addressLine1: addressLine1 ?? this.addressLine1,
    addressLine2: clearLine2 ? null : (addressLine2 ?? this.addressLine2),
    city: city,
    region: region,
    postalCode: postalCode,
    country: country,
    placeId: placeId,
  );

  String get streetLine =>
      [addressLine1, if (addressLine2 != null && addressLine2!.trim().isNotEmpty) addressLine2!].join(', ');
  String get cityLine => '$city, $region $postalCode';

  @override
  bool operator ==(Object other) =>
      other is PostalAddress &&
      other.addressLine1 == addressLine1 &&
      other.addressLine2 == addressLine2 &&
      other.city == city &&
      other.region == region &&
      other.postalCode == postalCode &&
      other.country == country;

  @override
  int get hashCode => Object.hash(addressLine1, addressLine2, city, region, postalCode, country);
}

enum AddressVerdict {
  /// A real, deliverable address.
  confirmed,

  /// Real, but tidied: use [AddressCheck.address].
  corrected,

  /// A real building with several units and none given.
  needsUnit,

  /// Well-formed, but the postal code belongs to another province or state: the donor may confirm it.
  looksWrong,

  /// Could not be confirmed.
  unconfirmed;

  static AddressVerdict fromJson(String? value) => switch (value) {
    'CONFIRMED' => AddressVerdict.confirmed,
    'CORRECTED' => AddressVerdict.corrected,
    'NEEDS_UNIT' => AddressVerdict.needsUnit,
    'LOOKS_WRONG' => AddressVerdict.looksWrong,
    _ => AddressVerdict.unconfirmed,
  };
}

class AddressCheck {
  final AddressVerdict verdict;
  final PostalAddress? address;
  final String? message;

  const AddressCheck({required this.verdict, this.address, this.message});

  factory AddressCheck.fromJson(Map<String, dynamic> json) => AddressCheck(
    verdict: AddressVerdict.fromJson(json['verdict'] as String?),
    address: json['address'] == null ? null : PostalAddress.fromJson(json['address'] as Map<String, dynamic>),
    message: json['message'] as String?,
  );
}

/// The two countries receipts can be issued to.
const kReceiptCountries = ['CA', 'US'];

const kCanadianProvinces = <String, String>{
  'AB': 'Alberta',
  'BC': 'British Columbia',
  'MB': 'Manitoba',
  'NB': 'New Brunswick',
  'NL': 'Newfoundland and Labrador',
  'NS': 'Nova Scotia',
  'NT': 'Northwest Territories',
  'NU': 'Nunavut',
  'ON': 'Ontario',
  'PE': 'Prince Edward Island',
  'QC': 'Quebec',
  'SK': 'Saskatchewan',
  'YT': 'Yukon',
};

const kUsStates = <String, String>{
  'AL': 'Alabama',
  'AK': 'Alaska',
  'AZ': 'Arizona',
  'AR': 'Arkansas',
  'CA': 'California',
  'CO': 'Colorado',
  'CT': 'Connecticut',
  'DE': 'Delaware',
  'DC': 'District of Columbia',
  'FL': 'Florida',
  'GA': 'Georgia',
  'HI': 'Hawaii',
  'ID': 'Idaho',
  'IL': 'Illinois',
  'IN': 'Indiana',
  'IA': 'Iowa',
  'KS': 'Kansas',
  'KY': 'Kentucky',
  'LA': 'Louisiana',
  'ME': 'Maine',
  'MD': 'Maryland',
  'MA': 'Massachusetts',
  'MI': 'Michigan',
  'MN': 'Minnesota',
  'MS': 'Mississippi',
  'MO': 'Missouri',
  'MT': 'Montana',
  'NE': 'Nebraska',
  'NV': 'Nevada',
  'NH': 'New Hampshire',
  'NJ': 'New Jersey',
  'NM': 'New Mexico',
  'NY': 'New York',
  'NC': 'North Carolina',
  'ND': 'North Dakota',
  'OH': 'Ohio',
  'OK': 'Oklahoma',
  'OR': 'Oregon',
  'PA': 'Pennsylvania',
  'RI': 'Rhode Island',
  'SC': 'South Carolina',
  'SD': 'South Dakota',
  'TN': 'Tennessee',
  'TX': 'Texas',
  'UT': 'Utah',
  'VT': 'Vermont',
  'VA': 'Virginia',
  'WA': 'Washington',
  'WV': 'West Virginia',
  'WI': 'Wisconsin',
  'WY': 'Wyoming',
  'PR': 'Puerto Rico',
  'GU': 'Guam',
  'VI': 'U.S. Virgin Islands',
  'AS': 'American Samoa',
  'MP': 'Northern Mariana Islands',
};

/// Province / state codes with their names, for [country].
Map<String, String> regionsFor(String country) => country.toUpperCase() == 'CA' ? kCanadianProvinces : kUsStates;

/// Local checks the form runs before it asks the server, so an obvious slip never costs a request.
/// The server checks again and is the one that decides.
String? validatePostalCode(String country, String raw) {
  final code = raw.trim().toUpperCase().replaceAll(RegExp(r'\s+'), ' ');
  if (country.toUpperCase() == 'CA') {
    // No D, F, I, O, Q or U; never starting with W or Z.
    final ok = RegExp(r'^[ABCEGHJ-NPRSTVXY]\d[ABCEGHJ-NPRSTV-Z] ?\d[ABCEGHJ-NPRSTV-Z]\d$').hasMatch(code);
    return ok ? null : 'Enter a Canadian postal code like M5V 3L9';
  }
  return RegExp(r'^\d{5}(-\d{4})?$').hasMatch(code.replaceAll(' ', '')) ? null : 'Enter a ZIP code like 02139';
}

/// A name as the tax authority knows it: letters, spaces and the punctuation real names use.
bool isPlausibleName(String name) {
  final n = name.trim();
  if (n.isEmpty || n.length > 80) return false;
  if (!RegExp(r"^[\p{L}][\p{L} .'’\-]*$", unicode: true).hasMatch(n)) return false;
  return true;
}
