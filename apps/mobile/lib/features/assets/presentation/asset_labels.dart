import '../../../l10n/app_text.dart';
import '../domain/asset.dart';

/// Category labels come from a server catalog, so a category added after this
/// release has no translation yet. Showing the raw code is honest and harmless;
/// inventing a name would be worse than showing an unfamiliar one.
const _categoryLabels = <String, String>{
  'category.air_conditioner': 'مكيف',
  'category.water_heater': 'سخان ماء',
  'category.refrigerator': 'ثلاجة',
  'category.freezer': 'فريزر',
  'category.washer': 'غسالة',
  'category.dryer': 'نشافة',
  'category.oven': 'فرن',
  'category.dishwasher': 'غسالة صحون',
  'category.water_pump': 'مضخة ماء',
  'category.water_tank': 'خزان ماء',
  'category.filter': 'فلتر',
  'category.elevator': 'مصعد',
  'category.fire_extinguisher': 'طفاية حريق',
  'category.smoke_detector': 'كاشف دخان',
  'category.tv': 'تلفاز',
  'category.router': 'راوتر',
  'category.generator': 'مولّد',
  'category.solar_equipment': 'معدات طاقة شمسية',
  'category.other': 'أخرى',
};

String categoryLabel(AssetCategory? category, String fallbackCode) =>
    category == null
    ? fallbackCode
    : _categoryLabels[category.labelKey] ?? category.code;

String conditionLabel(AssetCondition condition) => switch (condition) {
  AssetCondition.good => AppText.conditionGood,
  AssetCondition.fair => AppText.conditionFair,
  AssetCondition.poor => AppText.conditionPoor,
  AssetCondition.unknown => AppText.conditionUnknown,
};

String lifecycleLabel(AssetLifecycle lifecycle) => switch (lifecycle) {
  AssetLifecycle.active => AppText.lifecycleActive,
  AssetLifecycle.replaced => AppText.lifecycleReplaced,
  AssetLifecycle.retired => AppText.lifecycleRetired,
  AssetLifecycle.unknown => AppText.roleUnknown,
};

String identifierKindLabel(IdentifierKind kind) => switch (kind) {
  IdentifierKind.serial => AppText.identifierSerial,
  IdentifierKind.barcode => AppText.identifierBarcode,
  IdentifierKind.other => AppText.identifierOther,
};

/// Property keys are template keys from the catalog; an unknown one is shown as
/// written rather than hidden, so nothing the user stored ever disappears.
const _propertyLabels = <String, String>{
  'capacity_btu': 'القدرة (BTU)',
  'refrigerant': 'نوع الغاز',
  'filter_type': 'نوع الفلتر',
  'installed_by': 'جهة التركيب',
  'capacity_liters': 'السعة (لتر)',
  'power_source': 'مصدر الطاقة',
  'element_type': 'نوع السخان',
  'energy_rating': 'كفاءة الطاقة',
  'capacity_kg': 'السعة (كجم)',
  'vent_type': 'نوع التهوية',
  'place_settings': 'عدد الأطقم',
  'power_kw': 'القدرة (كيلوواط)',
  'flow_rate': 'معدل التدفق',
  'material': 'المادة',
  'location_note': 'ملاحظة الموقع',
  'stage_count': 'عدد المراحل',
  'cartridge_type': 'نوع الخرطوشة',
  'capacity_persons': 'السعة (أشخاص)',
  'service_provider': 'جهة الصيانة',
  'agent_type': 'مادة الإطفاء',
  'weight_kg': 'الوزن (كجم)',
  'inspection_due_note': 'ملاحظة الفحص',
  'sensor_type': 'نوع الحساس',
  'screen_size_inch': 'حجم الشاشة (بوصة)',
  'panel_type': 'نوع الشاشة',
  'isp': 'مزود الخدمة',
  'wifi_standard': 'معيار الواي فاي',
  'fuel_type': 'نوع الوقود',
  'panel_count': 'عدد الألواح',
  'inverter_model': 'موديل الإنفرتر',
  'capacity_kw': 'القدرة (كيلوواط)',
};

String propertyLabel(String key) => _propertyLabels[key] ?? key;
