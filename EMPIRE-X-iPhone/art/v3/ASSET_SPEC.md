# EMPIRE X 2.0 — قائمة الأصول الفنية (Asset Spec)

مولَّدة من `tools/gen.py` — عدد الأصول: **152**. أي تعديل يتم في gen.py ثم تشغيله.

## القواعد العامة

- **الكاميرا:** كاميرا 3/4 مرتفعة (≈45° للأسفل) بمنظور خفيف — نفس الزاوية في كل الأصول
- **الإضاءة:** مفتاح دافئ #FFB86B من أعلى-يمين-خلف (غروب منخفض ≈25° فوق الأفق)، تعبئة باردة #5A6AA8 من اليسار، الظلال تسقط نحو أسفل-يسار، توهج ذهبي من النوافذ
- **الأسلوب:** لوحة مرسومة سينمائية واقعية-فانتازية (مستوى ألعاب استراتيجية جوال AAA)، حجر رملي دافئ، أسقف خضراء-زمردية، رايات خضراء بشعار X ذهبي، تفاصيل معمارية دقيقة وملمس واضح، بلا نصوص ولا واجهة
- **عالم المشهد:** 3072×1920 بكسل (يُعرض بالسحب والتكبير على الجوال؛ التأليف بضعف الدقة المعروضة).
- **الشفافية:** كل PNG بخلفية ألفا حقيقية. ChatGPT لا يضمن الشفافية: أنشئ الأصل على **خلفية خضراء نقية #00FF00 مسطحة بلا ظل على الخلفية**، وسيزيلها `tools/import.py` تلقائيًا (chroma key + إزالة الانسكاب الأخضر).
- **الصيغة:** PNG-24 ألفا للعناصر؛ JPG جودة 90 للسماء/البانر فقط؛ أحجام نهائية مذكورة؛ بعدها يحوّل الاستيراد إلى WebP تلقائيًا.
- **المرساة (anchor):** `bottom-center` = منتصف أسفل المبنى (نقطة التلامس بالأرض) — اترك هامش 4% أسفل المبنى. المبنى يملأ ~85% من عرض الصورة.
- **الظلال:** مسقط ظل ناعم أسفل-يسار مرسوم **داخل** الصورة بألفا شبه شفاف، حتى لا يظهر قص حاد.
- **التسمية:** حرفيًا كما في عمود الملف. ضع الملفات الخام في `art/v3/inbox/` بنفس الاسم (أي امتداد png/jpg/webp)، ثم `python3 art/v3/tools/import.py`.
- **بلا نصوص ولا شعارات محمية ولا نسخ من ألعاب أخرى.**

## ترتيب الطبقات (من الخلف إلى الأمام)

| الطبقة | المحتوى | z |
|---|---|---|
| L0 | سماء | 0 |
| L1 | جبال بعيدة | 1 |
| L2 | تلال/غابات متوسطة | 2 |
| L3 | الأرض والساحة والطرق | 3 |
| L4 | الأسوار الخلفية | 4 |
| L5 | **المباني** (كل مبنى مستقل، يُرتَّب حسب y ثم z) | 5 |
| L6 | وهج النوافذ | 6 |
| L7 | حركة: أعلام، مواطنون، جنود، شلال، نافورة، دخان، طيور | 7 |
| L8 | أشجار وصخور أمامية | 8 |
| L9 | السور الأمامي والدرج | 9 |
| L10 | ضباب، أشعة، ظلال سحب، مؤثرات الترقية والإنجاز | 10 |
| L11 | مقدمة (رايات حمراء، ضباب حواف) | 11 |
| UI | شخصيات، أيقونات، عناصر واجهة | 20+ |

## المباني ومستويات التطوير

القصر 5 أنماط، وبقية المباني الـ11 أربعة أنماط لكل منها، + حالة «تحت الإنشاء» لكل مبنى. تتطابق البصمة (footprint) بين الأنماط لتبديل سلس. t1: مستوى 1–5 (بسيط/خشبي) · t2: مستوى 6–12 (حجري محسّن) · t3: مستوى 13–20 (فاخر) · t4: مستوى 21+ (مهيب) · t5: مستوى 28+ (أسطوري) — للقصر فقط


## طبقات المشهد (8)

| المعرّف | الملف | المقاس | الصيغة | شفاف | المرساة | الوصف |
|---|---|---|---|---|---|---|
| L0_sky | `scene/L0_sky.jpg` | 3072×1920 | jpg | لا | top-left | سماء غروب درامية بغيوم ملونة (برتقالي/وردي/أزرق ليلي)، بلا أرض |
| L1_mountains_far | `scene/L1_mountains_far.png` | 3072×900 | png | نعم | bottom | سلسلة جبال زرقاء بعيدة بضباب جوي وثلج على القمم، حافة سفلية تتلاشى |
| L2_hills_mid | `scene/L2_hills_mid.png` | 3072×700 | png | نعم | bottom | تلال وغابات متوسطة البعد بإضاءة غروب، حافة سفلية متلاشية |
| L3_ground | `scene/L3_ground.png` | 3072×1300 | png | نعم | bottom | أرض المدينة الكاملة بلا مبانٍ: تضاريس، ساحة دائرية بنافورة حجرية (بدون ماء متحرك)، طرق مرصوفة، حقول، أنهار، حواف مخرمة شفافة، مواضع فارغة (أساسات) للمباني |
| L4_walls_back | `scene/L4_walls_back.png` | 3072×500 | png | نعم | bottom | أسوار وأبراج الجدار الخلفي فقط (بلا قصر) |
| L8_trees | `scene/L8_trees.png` | 3072×1300 | png | نعم | bottom | غابات وأشجار أمامية وصخور موزعة، شفافة، تُطبَّق فوق المباني الخلفية |
| L9_walls_front | `scene/L9_walls_front.png` | 3072×520 | png | نعم | bottom | السور الأمامي والدرج الكبير والبوابة وأعمدة الرايات الأمامية الحمراء |
| L11_foreground | `scene/L11_foreground.png` | 3072×700 | png | نعم | bottom | عناصر مقدمة قريبة: رايات حمراء كبيرة بأعمدة، حواف ضباب، أوراق، تُعتّم نحو الحواف |

## المباني (حسب المستوى) (49)

| المعرّف | الملف | المقاس | الصيغة | شفاف | المرساة | الوصف |
|---|---|---|---|---|---|---|
| b_hq_t1 | `buildings/hq/hq_t1.png` | 2048×1536 | png | نعم | bottom-center | القصر — مستوى 1–5 (بسيط/خشبي): قصر فخم ضخم بأبراج وقباب ذهبية وبوابة كبرى وعلم X أخضر — موضع المبنى على العالم x=1536 y=1010 (قاعدة المبنى) |
| b_hq_t2 | `buildings/hq/hq_t2.png` | 2048×1536 | png | نعم | bottom-center | القصر — مستوى 6–12 (حجري محسّن): قصر فخم ضخم بأبراج وقباب ذهبية وبوابة كبرى وعلم X أخضر — موضع المبنى على العالم x=1536 y=1010 (قاعدة المبنى) |
| b_hq_t3 | `buildings/hq/hq_t3.png` | 2048×1536 | png | نعم | bottom-center | القصر — مستوى 13–20 (فاخر): قصر فخم ضخم بأبراج وقباب ذهبية وبوابة كبرى وعلم X أخضر — موضع المبنى على العالم x=1536 y=1010 (قاعدة المبنى) |
| b_hq_t4 | `buildings/hq/hq_t4.png` | 2048×1536 | png | نعم | bottom-center | القصر — مستوى 21+ (مهيب): قصر فخم ضخم بأبراج وقباب ذهبية وبوابة كبرى وعلم X أخضر — موضع المبنى على العالم x=1536 y=1010 (قاعدة المبنى) |
| b_hq_t5 | `buildings/hq/hq_t5.png` | 2048×1536 | png | نعم | bottom-center | القصر — مستوى 28+ (أسطوري) — للقصر فقط: قصر فخم ضخم بأبراج وقباب ذهبية وبوابة كبرى وعلم X أخضر — موضع المبنى على العالم x=1536 y=1010 (قاعدة المبنى) |
| b_treasury_t1 | `buildings/treasury/treasury_t1.png` | 1024×1024 | png | نعم | bottom-center | الخزينة — مستوى 1–5 (بسيط/خشبي): مبنى خزينة محصّن بقبة ذهبية وأبواب حديدية — موضع المبنى على العالم x=1010 y=1180 (قاعدة المبنى) |
| b_treasury_t2 | `buildings/treasury/treasury_t2.png` | 1024×1024 | png | نعم | bottom-center | الخزينة — مستوى 6–12 (حجري محسّن): مبنى خزينة محصّن بقبة ذهبية وأبواب حديدية — موضع المبنى على العالم x=1010 y=1180 (قاعدة المبنى) |
| b_treasury_t3 | `buildings/treasury/treasury_t3.png` | 1024×1024 | png | نعم | bottom-center | الخزينة — مستوى 13–20 (فاخر): مبنى خزينة محصّن بقبة ذهبية وأبواب حديدية — موضع المبنى على العالم x=1010 y=1180 (قاعدة المبنى) |
| b_treasury_t4 | `buildings/treasury/treasury_t4.png` | 1024×1024 | png | نعم | bottom-center | الخزينة — مستوى 21+ (مهيب): مبنى خزينة محصّن بقبة ذهبية وأبواب حديدية — موضع المبنى على العالم x=1010 y=1180 (قاعدة المبنى) |
| b_market_t1 | `buildings/market/market_t1.png` | 1024×1024 | png | نعم | bottom-center | السوق — مستوى 1–5 (بسيط/خشبي): سوق مغطى بأقمشة ملونة وأكشاك وبضائع — موضع المبنى على العالم x=760 y=1300 (قاعدة المبنى) |
| b_market_t2 | `buildings/market/market_t2.png` | 1024×1024 | png | نعم | bottom-center | السوق — مستوى 6–12 (حجري محسّن): سوق مغطى بأقمشة ملونة وأكشاك وبضائع — موضع المبنى على العالم x=760 y=1300 (قاعدة المبنى) |
| b_market_t3 | `buildings/market/market_t3.png` | 1024×1024 | png | نعم | bottom-center | السوق — مستوى 13–20 (فاخر): سوق مغطى بأقمشة ملونة وأكشاك وبضائع — موضع المبنى على العالم x=760 y=1300 (قاعدة المبنى) |
| b_market_t4 | `buildings/market/market_t4.png` | 1024×1024 | png | نعم | bottom-center | السوق — مستوى 21+ (مهيب): سوق مغطى بأقمشة ملونة وأكشاك وبضائع — موضع المبنى على العالم x=760 y=1300 (قاعدة المبنى) |
| b_farm_t1 | `buildings/farm/farm_t1.png` | 1024×1024 | png | نعم | bottom-center | المزرعة — مستوى 1–5 (بسيط/خشبي): حقول قمح ومخزن حبوب وطاحونة — موضع المبنى على العالم x=520 y=1450 (قاعدة المبنى) |
| b_farm_t2 | `buildings/farm/farm_t2.png` | 1024×1024 | png | نعم | bottom-center | المزرعة — مستوى 6–12 (حجري محسّن): حقول قمح ومخزن حبوب وطاحونة — موضع المبنى على العالم x=520 y=1450 (قاعدة المبنى) |
| b_farm_t3 | `buildings/farm/farm_t3.png` | 1024×1024 | png | نعم | bottom-center | المزرعة — مستوى 13–20 (فاخر): حقول قمح ومخزن حبوب وطاحونة — موضع المبنى على العالم x=520 y=1450 (قاعدة المبنى) |
| b_farm_t4 | `buildings/farm/farm_t4.png` | 1024×1024 | png | نعم | bottom-center | المزرعة — مستوى 21+ (مهيب): حقول قمح ومخزن حبوب وطاحونة — موضع المبنى على العالم x=520 y=1450 (قاعدة المبنى) |
| b_lumberyard_t1 | `buildings/lumberyard/lumberyard_t1.png` | 1024×1024 | png | نعم | bottom-center | معسكر الأخشاب — مستوى 1–5 (بسيط/خشبي): معسكر أخشاب بجذوع ومنشار وأكواخ — موضع المبنى على العالم x=2500 y=1180 (قاعدة المبنى) |
| b_lumberyard_t2 | `buildings/lumberyard/lumberyard_t2.png` | 1024×1024 | png | نعم | bottom-center | معسكر الأخشاب — مستوى 6–12 (حجري محسّن): معسكر أخشاب بجذوع ومنشار وأكواخ — موضع المبنى على العالم x=2500 y=1180 (قاعدة المبنى) |
| b_lumberyard_t3 | `buildings/lumberyard/lumberyard_t3.png` | 1024×1024 | png | نعم | bottom-center | معسكر الأخشاب — مستوى 13–20 (فاخر): معسكر أخشاب بجذوع ومنشار وأكواخ — موضع المبنى على العالم x=2500 y=1180 (قاعدة المبنى) |
| b_lumberyard_t4 | `buildings/lumberyard/lumberyard_t4.png` | 1024×1024 | png | نعم | bottom-center | معسكر الأخشاب — مستوى 21+ (مهيب): معسكر أخشاب بجذوع ومنشار وأكواخ — موضع المبنى على العالم x=2500 y=1180 (قاعدة المبنى) |
| b_quarry_t1 | `buildings/quarry/quarry_t1.png` | 1024×1024 | png | نعم | bottom-center | المحجر — مستوى 1–5 (بسيط/خشبي): محجر حجري برافعة وكتل حجرية — موضع المبنى على العالم x=2640 y=1000 (قاعدة المبنى) |
| b_quarry_t2 | `buildings/quarry/quarry_t2.png` | 1024×1024 | png | نعم | bottom-center | المحجر — مستوى 6–12 (حجري محسّن): محجر حجري برافعة وكتل حجرية — موضع المبنى على العالم x=2640 y=1000 (قاعدة المبنى) |
| b_quarry_t3 | `buildings/quarry/quarry_t3.png` | 1024×1024 | png | نعم | bottom-center | المحجر — مستوى 13–20 (فاخر): محجر حجري برافعة وكتل حجرية — موضع المبنى على العالم x=2640 y=1000 (قاعدة المبنى) |
| b_quarry_t4 | `buildings/quarry/quarry_t4.png` | 1024×1024 | png | نعم | bottom-center | المحجر — مستوى 21+ (مهيب): محجر حجري برافعة وكتل حجرية — موضع المبنى على العالم x=2640 y=1000 (قاعدة المبنى) |
| b_mine_t1 | `buildings/mine/mine_t1.png` | 1024×1024 | png | نعم | bottom-center | منجم الحديد — مستوى 1–5 (بسيط/خشبي): مدخل منجم بعربات وسقالات خشبية — موضع المبنى على العالم x=2800 y=1350 (قاعدة المبنى) |
| b_mine_t2 | `buildings/mine/mine_t2.png` | 1024×1024 | png | نعم | bottom-center | منجم الحديد — مستوى 6–12 (حجري محسّن): مدخل منجم بعربات وسقالات خشبية — موضع المبنى على العالم x=2800 y=1350 (قاعدة المبنى) |
| b_mine_t3 | `buildings/mine/mine_t3.png` | 1024×1024 | png | نعم | bottom-center | منجم الحديد — مستوى 13–20 (فاخر): مدخل منجم بعربات وسقالات خشبية — موضع المبنى على العالم x=2800 y=1350 (قاعدة المبنى) |
| b_mine_t4 | `buildings/mine/mine_t4.png` | 1024×1024 | png | نعم | bottom-center | منجم الحديد — مستوى 21+ (مهيب): مدخل منجم بعربات وسقالات خشبية — موضع المبنى على العالم x=2800 y=1350 (قاعدة المبنى) |
| b_warehouse_t1 | `buildings/warehouse/warehouse_t1.png` | 1024×1024 | png | نعم | bottom-center | المستودع — مستوى 1–5 (بسيط/خشبي): مستودع ضخم بأكياس وصناديق وسقف أحمر — موضع المبنى على العالم x=2150 y=1380 (قاعدة المبنى) |
| b_warehouse_t2 | `buildings/warehouse/warehouse_t2.png` | 1024×1024 | png | نعم | bottom-center | المستودع — مستوى 6–12 (حجري محسّن): مستودع ضخم بأكياس وصناديق وسقف أحمر — موضع المبنى على العالم x=2150 y=1380 (قاعدة المبنى) |
| b_warehouse_t3 | `buildings/warehouse/warehouse_t3.png` | 1024×1024 | png | نعم | bottom-center | المستودع — مستوى 13–20 (فاخر): مستودع ضخم بأكياس وصناديق وسقف أحمر — موضع المبنى على العالم x=2150 y=1380 (قاعدة المبنى) |
| b_warehouse_t4 | `buildings/warehouse/warehouse_t4.png` | 1024×1024 | png | نعم | bottom-center | المستودع — مستوى 21+ (مهيب): مستودع ضخم بأكياس وصناديق وسقف أحمر — موضع المبنى على العالم x=2150 y=1380 (قاعدة المبنى) |
| b_barracks_t1 | `buildings/barracks/barracks_t1.png` | 1024×1024 | png | نعم | bottom-center | الثكنة — مستوى 1–5 (بسيط/خشبي): ثكنة عسكرية بأبراج ورايات وساحة تدريب — موضع المبنى على العالم x=2400 y=1480 (قاعدة المبنى) |
| b_barracks_t2 | `buildings/barracks/barracks_t2.png` | 1024×1024 | png | نعم | bottom-center | الثكنة — مستوى 6–12 (حجري محسّن): ثكنة عسكرية بأبراج ورايات وساحة تدريب — موضع المبنى على العالم x=2400 y=1480 (قاعدة المبنى) |
| b_barracks_t3 | `buildings/barracks/barracks_t3.png` | 1024×1024 | png | نعم | bottom-center | الثكنة — مستوى 13–20 (فاخر): ثكنة عسكرية بأبراج ورايات وساحة تدريب — موضع المبنى على العالم x=2400 y=1480 (قاعدة المبنى) |
| b_barracks_t4 | `buildings/barracks/barracks_t4.png` | 1024×1024 | png | نعم | bottom-center | الثكنة — مستوى 21+ (مهيب): ثكنة عسكرية بأبراج ورايات وساحة تدريب — موضع المبنى على العالم x=2400 y=1480 (قاعدة المبنى) |
| b_energy_plant_t1 | `buildings/energy_plant/energy_plant_t1.png` | 1024×1024 | png | نعم | bottom-center | محطة الطاقة — مستوى 1–5 (بسيط/خشبي): محطة طاقة بمداخن وتوربينات وتوهج أزرق — موضع المبنى على العالم x=1180 y=1520 (قاعدة المبنى) |
| b_energy_plant_t2 | `buildings/energy_plant/energy_plant_t2.png` | 1024×1024 | png | نعم | bottom-center | محطة الطاقة — مستوى 6–12 (حجري محسّن): محطة طاقة بمداخن وتوربينات وتوهج أزرق — موضع المبنى على العالم x=1180 y=1520 (قاعدة المبنى) |
| b_energy_plant_t3 | `buildings/energy_plant/energy_plant_t3.png` | 1024×1024 | png | نعم | bottom-center | محطة الطاقة — مستوى 13–20 (فاخر): محطة طاقة بمداخن وتوربينات وتوهج أزرق — موضع المبنى على العالم x=1180 y=1520 (قاعدة المبنى) |
| b_energy_plant_t4 | `buildings/energy_plant/energy_plant_t4.png` | 1024×1024 | png | نعم | bottom-center | محطة الطاقة — مستوى 21+ (مهيب): محطة طاقة بمداخن وتوربينات وتوهج أزرق — موضع المبنى على العالم x=1180 y=1520 (قاعدة المبنى) |
| b_water_well_t1 | `buildings/water_well/water_well_t1.png` | 768×768 | png | نعم | bottom-center | بئر المياه — مستوى 1–5 (بسيط/خشبي): بئر مياه حجري ببكرة ومضخة وقناة — موضع المبنى على العالم x=1900 y=1560 (قاعدة المبنى) |
| b_water_well_t2 | `buildings/water_well/water_well_t2.png` | 768×768 | png | نعم | bottom-center | بئر المياه — مستوى 6–12 (حجري محسّن): بئر مياه حجري ببكرة ومضخة وقناة — موضع المبنى على العالم x=1900 y=1560 (قاعدة المبنى) |
| b_water_well_t3 | `buildings/water_well/water_well_t3.png` | 768×768 | png | نعم | bottom-center | بئر المياه — مستوى 13–20 (فاخر): بئر مياه حجري ببكرة ومضخة وقناة — موضع المبنى على العالم x=1900 y=1560 (قاعدة المبنى) |
| b_water_well_t4 | `buildings/water_well/water_well_t4.png` | 768×768 | png | نعم | bottom-center | بئر المياه — مستوى 21+ (مهيب): بئر مياه حجري ببكرة ومضخة وقناة — موضع المبنى على العالم x=1900 y=1560 (قاعدة المبنى) |
| b_pharmacy_t1 | `buildings/pharmacy/pharmacy_t1.png` | 1024×1024 | png | نعم | bottom-center | مصنع الدواء — مستوى 1–5 (بسيط/خشبي): مصنع دواء بأنابيب وقوارير وأسقف زجاجية — موضع المبنى على العالم x=700 y=1090 (قاعدة المبنى) |
| b_pharmacy_t2 | `buildings/pharmacy/pharmacy_t2.png` | 1024×1024 | png | نعم | bottom-center | مصنع الدواء — مستوى 6–12 (حجري محسّن): مصنع دواء بأنابيب وقوارير وأسقف زجاجية — موضع المبنى على العالم x=700 y=1090 (قاعدة المبنى) |
| b_pharmacy_t3 | `buildings/pharmacy/pharmacy_t3.png` | 1024×1024 | png | نعم | bottom-center | مصنع الدواء — مستوى 13–20 (فاخر): مصنع دواء بأنابيب وقوارير وأسقف زجاجية — موضع المبنى على العالم x=700 y=1090 (قاعدة المبنى) |
| b_pharmacy_t4 | `buildings/pharmacy/pharmacy_t4.png` | 1024×1024 | png | نعم | bottom-center | مصنع الدواء — مستوى 21+ (مهيب): مصنع دواء بأنابيب وقوارير وأسقف زجاجية — موضع المبنى على العالم x=700 y=1090 (قاعدة المبنى) |

## حالات المباني (12)

| المعرّف | الملف | المقاس | الصيغة | شفاف | المرساة | الوصف |
|---|---|---|---|---|---|---|
| b_hq_construct | `buildings/hq/hq_construct.png` | 2048×1536 | png | نعم | bottom-center | القصر — تحت الإنشاء: سقالات وأخشاب وغبار، نفس البصمة (footprint) للمبنى — يظهر أثناء البناء/الترقية |
| b_treasury_construct | `buildings/treasury/treasury_construct.png` | 1024×1024 | png | نعم | bottom-center | الخزينة — تحت الإنشاء: سقالات وأخشاب وغبار، نفس البصمة (footprint) للمبنى — يظهر أثناء البناء/الترقية |
| b_market_construct | `buildings/market/market_construct.png` | 1024×1024 | png | نعم | bottom-center | السوق — تحت الإنشاء: سقالات وأخشاب وغبار، نفس البصمة (footprint) للمبنى — يظهر أثناء البناء/الترقية |
| b_farm_construct | `buildings/farm/farm_construct.png` | 1024×1024 | png | نعم | bottom-center | المزرعة — تحت الإنشاء: سقالات وأخشاب وغبار، نفس البصمة (footprint) للمبنى — يظهر أثناء البناء/الترقية |
| b_lumberyard_construct | `buildings/lumberyard/lumberyard_construct.png` | 1024×1024 | png | نعم | bottom-center | معسكر الأخشاب — تحت الإنشاء: سقالات وأخشاب وغبار، نفس البصمة (footprint) للمبنى — يظهر أثناء البناء/الترقية |
| b_quarry_construct | `buildings/quarry/quarry_construct.png` | 1024×1024 | png | نعم | bottom-center | المحجر — تحت الإنشاء: سقالات وأخشاب وغبار، نفس البصمة (footprint) للمبنى — يظهر أثناء البناء/الترقية |
| b_mine_construct | `buildings/mine/mine_construct.png` | 1024×1024 | png | نعم | bottom-center | منجم الحديد — تحت الإنشاء: سقالات وأخشاب وغبار، نفس البصمة (footprint) للمبنى — يظهر أثناء البناء/الترقية |
| b_warehouse_construct | `buildings/warehouse/warehouse_construct.png` | 1024×1024 | png | نعم | bottom-center | المستودع — تحت الإنشاء: سقالات وأخشاب وغبار، نفس البصمة (footprint) للمبنى — يظهر أثناء البناء/الترقية |
| b_barracks_construct | `buildings/barracks/barracks_construct.png` | 1024×1024 | png | نعم | bottom-center | الثكنة — تحت الإنشاء: سقالات وأخشاب وغبار، نفس البصمة (footprint) للمبنى — يظهر أثناء البناء/الترقية |
| b_energy_plant_construct | `buildings/energy_plant/energy_plant_construct.png` | 1024×1024 | png | نعم | bottom-center | محطة الطاقة — تحت الإنشاء: سقالات وأخشاب وغبار، نفس البصمة (footprint) للمبنى — يظهر أثناء البناء/الترقية |
| b_water_well_construct | `buildings/water_well/water_well_construct.png` | 768×768 | png | نعم | bottom-center | بئر المياه — تحت الإنشاء: سقالات وأخشاب وغبار، نفس البصمة (footprint) للمبنى — يظهر أثناء البناء/الترقية |
| b_pharmacy_construct | `buildings/pharmacy/pharmacy_construct.png` | 1024×1024 | png | نعم | bottom-center | مصنع الدواء — تحت الإنشاء: سقالات وأخشاب وغبار، نفس البصمة (footprint) للمبنى — يظهر أثناء البناء/الترقية |

## مؤثرات (10)

| المعرّف | الملف | المقاس | الصيغة | شفاف | المرساة | الوصف |
|---|---|---|---|---|---|---|
| fx_windows_glow | `fx/windows_glow_hq.png` | 2048×1536 | png | نعم | bottom-center | طبقة إضاءة النوافذ والمشاعل للقصر فقط (إضافية Additive على خلفية شفافة) بنفس بصمة hq_t* |
| fx_mist_a | `fx/fx_mist_a.png` | 2048×512 | png | نعم | center | طبقة ضباب أفقية ناعمة قابلة للتكرار أفقيًا (seamless) شبه شفافة |
| fx_mist_b | `fx/fx_mist_b.png` | 2048×512 | png | نعم | center | طبقة ضباب ثانية مختلفة |
| fx_godrays | `fx/fx_godrays.png` | 1536×1536 | png | نعم | center | أشعة شمس مائلة من أعلى اليمين على أسود (Screen blend) PNG ألفا |
| fx_cloudshadow | `fx/fx_cloudshadow.png` | 2048×1024 | png | نعم | center | ظلال سحب ناعمة على الأرض (تكرار سلس) |
| fx_levelup_ring | `fx/fx_levelup_ring.png` | 1024×128 | png | نعم | center | حلقة ترقية ذهبية متوهجة تتوسع (8 إطارات 1024×128) |
| fx_sparkle | `fx/fx_sparkle.png` | 1024×128 | png | نعم | center | شرارات ذهبية (8 إطارات 1024×128) |
| fx_build_dust | `fx/fx_build_dust.png` | 2048×256 | png | نعم | center | غبار بناء (8 إطارات 2048×256) |
| fx_achievement_burst | `fx/fx_achievement_burst.png` | 2048×256 | png | نعم | center | انفجار نجوم/أشعة للإنجازات (8 إطارات 2048×256) |
| fx_coin_burst | `fx/fx_coin_burst.png` | 2048×256 | png | نعم | center | عملات ذهبية تتناثر (8 إطارات 2048×256) |

## أوراق حركة (Sprite sheets) (13)

| المعرّف | الملف | المقاس | الصيغة | شفاف | المرساة | الوصف |
|---|---|---|---|---|---|---|
| anim_flag_green | `anim/flag_green_sheet.png` | 2048×512 | png | نعم | bottom-center | علم أخضر بشعار X ذهبي — 8 إطارات تموّج — شبكة 8×1، كل إطار 256×512، خلفية شفافة |
| anim_flag_red | `anim/flag_red_sheet.png` | 2048×512 | png | نعم | bottom-center | علم أحمر ممزق ضخم للمقدمة — 8 إطارات — شبكة 8×1، كل إطار 256×512، خلفية شفافة |
| anim_citizen_a | `anim/citizen_a_walk.png` | 2048×512 | png | نعم | bottom-center | مواطن يمشي (رجل بثوب) — دورة مشي 8 إطارات — شبكة 8×1، كل إطار 256×512؛ يُعكس أفقيًا لاتجاه آخر |
| anim_citizen_b | `anim/citizen_b_walk.png` | 2048×512 | png | نعم | bottom-center | مواطنة تحمل سلة — دورة مشي 8 إطارات — شبكة 8×1، كل إطار 256×512؛ يُعكس أفقيًا لاتجاه آخر |
| anim_soldier_inf | `anim/soldier_inf_walk.png` | 2048×512 | png | نعم | bottom-center | جندي مشاة بدرع ورمح — دورة مشي 8 إطارات — شبكة 8×1، كل إطار 256×512؛ يُعكس أفقيًا لاتجاه آخر |
| anim_soldier_archer | `anim/soldier_archer_walk.png` | 2048×512 | png | نعم | bottom-center | رامٍ بقوس — دورة مشي 8 إطارات — شبكة 8×1، كل إطار 256×512؛ يُعكس أفقيًا لاتجاه آخر |
| anim_soldier_cav | `anim/soldier_cav_walk.png` | 2048×512 | png | نعم | bottom-center | فارس على حصان — دورة مشي 8 إطارات — شبكة 8×1، كل إطار 256×512؛ يُعكس أفقيًا لاتجاه آخر |
| anim_worker | `anim/worker_walk.png` | 2048×512 | png | نعم | bottom-center | عامل بناء بمطرقة — دورة مشي 8 إطارات — شبكة 8×1، كل إطار 256×512؛ يُعكس أفقيًا لاتجاه آخر |
| anim_waterfall | `anim/waterfall_sheet.png` | 2048×512 | png | نعم | bottom-center | شلال + بخار — 2048x512 شبكة 8×1 (256×512) |
| anim_fountain | `anim/fountain_sheet.png` | 2048×256 | png | نعم | bottom-center | نافورة الساحة — رذاذ — 2048x256 شبكة 8×1 (256×256) |
| anim_smoke | `anim/smoke_sheet.png` | 2048×256 | png | نعم | bottom-center | دخان مداخن — 2048x256 شبكة 8×1 |
| anim_birds | `anim/birds_sheet.png` | 2048×256 | png | نعم | bottom-center | طيور تحلّق — 2048x256 شبكة 8×1 |
| anim_fire_torch | `anim/fire_torch_sheet.png` | 1024×128 | png | نعم | bottom-center | شعلة مشعل — 1024x128 شبكة 8×1 (128×128) |

## الشخصيات (9)

| المعرّف | الملف | المقاس | الصيغة | شفاف | المرساة | الوصف |
|---|---|---|---|---|---|---|
| char_ruler_full | `characters/ruler_full.png` | 1024×1536 | png | نعم | bottom-center | الحاكم (القائد إياد) — جسم كامل: حاكم مهيب بتاج ذهبي ولحية قصيرة ودرع ملكي وعباءة خضراء-ذهبية، واقعي سينمائي |
| char_ruler_bust | `characters/ruler_bust.png` | 768×768 | png | نعم | bottom-center | الحاكم (القائد إياد) — نصف جسم/بورتريه دائري للشريط العلوي |
| char_ruler_icon | `characters/ruler_icon.png` | 256×256 | png | نعم | center | الحاكم (القائد إياد) — أيقونة وجه 256 (للشارات) |
| char_minister_full | `characters/minister_full.png` | 1024×1536 | png | نعم | bottom-center | الوزير — جسم كامل: وزير حكيم بعمامة بيضاء-ذهبية ولحية رمادية وجبة خضراء |
| char_minister_bust | `characters/minister_bust.png` | 768×768 | png | نعم | bottom-center | الوزير — نصف جسم/بورتريه دائري للشريط العلوي |
| char_minister_icon | `characters/minister_icon.png` | 256×256 | png | نعم | center | الوزير — أيقونة وجه 256 (للشارات) |
| char_general_1 | `characters/general_1_bust.png` | 768×768 | png | نعم | bottom-center | قائد عسكري 1 — بورتريه (أزياء/ألوان مختلفة) |
| char_general_2 | `characters/general_2_bust.png` | 768×768 | png | نعم | bottom-center | قائد عسكري 2 — بورتريه (أزياء/ألوان مختلفة) |
| char_general_3 | `characters/general_3_bust.png` | 768×768 | png | نعم | bottom-center | قائد عسكري 3 — بورتريه (أزياء/ألوان مختلفة) |

## الأيقونات (44)

| المعرّف | الملف | المقاس | الصيغة | شفاف | المرساة | الوصف |
|---|---|---|---|---|---|---|
| ic_res_gold | `icons/resources/gold.png` | 256×256 | png | نعم | center | أيقونة مورد ذهب: ثلاثية الأبعاد مرسومة بلمعان ذهبي-مادة مناسبة، حد ذهبي رفيع، موحّدة الإضاءة (من أعلى-يسار) |
| ic_res_food | `icons/resources/food.png` | 256×256 | png | نعم | center | أيقونة مورد غذاء: ثلاثية الأبعاد مرسومة بلمعان ذهبي-مادة مناسبة، حد ذهبي رفيع، موحّدة الإضاءة (من أعلى-يسار) |
| ic_res_wood | `icons/resources/wood.png` | 256×256 | png | نعم | center | أيقونة مورد خشب: ثلاثية الأبعاد مرسومة بلمعان ذهبي-مادة مناسبة، حد ذهبي رفيع، موحّدة الإضاءة (من أعلى-يسار) |
| ic_res_stone | `icons/resources/stone.png` | 256×256 | png | نعم | center | أيقونة مورد حجر: ثلاثية الأبعاد مرسومة بلمعان ذهبي-مادة مناسبة، حد ذهبي رفيع، موحّدة الإضاءة (من أعلى-يسار) |
| ic_res_iron | `icons/resources/iron.png` | 256×256 | png | نعم | center | أيقونة مورد حديد: ثلاثية الأبعاد مرسومة بلمعان ذهبي-مادة مناسبة، حد ذهبي رفيع، موحّدة الإضاءة (من أعلى-يسار) |
| ic_res_energy | `icons/resources/energy.png` | 256×256 | png | نعم | center | أيقونة مورد طاقة: ثلاثية الأبعاد مرسومة بلمعان ذهبي-مادة مناسبة، حد ذهبي رفيع، موحّدة الإضاءة (من أعلى-يسار) |
| ic_res_water | `icons/resources/water.png` | 256×256 | png | نعم | center | أيقونة مورد ماء: ثلاثية الأبعاد مرسومة بلمعان ذهبي-مادة مناسبة، حد ذهبي رفيع، موحّدة الإضاءة (من أعلى-يسار) |
| ic_res_fuel | `icons/resources/fuel.png` | 256×256 | png | نعم | center | أيقونة مورد وقود: ثلاثية الأبعاد مرسومة بلمعان ذهبي-مادة مناسبة، حد ذهبي رفيع، موحّدة الإضاءة (من أعلى-يسار) |
| ic_res_medicine | `icons/resources/medicine.png` | 256×256 | png | نعم | center | أيقونة مورد دواء: ثلاثية الأبعاد مرسومة بلمعان ذهبي-مادة مناسبة، حد ذهبي رفيع، موحّدة الإضاءة (من أعلى-يسار) |
| ic_res_gems | `icons/resources/gems.png` | 256×256 | png | نعم | center | أيقونة مورد جواهر: ثلاثية الأبعاد مرسومة بلمعان ذهبي-مادة مناسبة، حد ذهبي رفيع، موحّدة الإضاءة (من أعلى-يسار) |
| ic_ui_build | `icons/ui/build.png` | 256×256 | png | نعم | center | أيقونة واجهة «بناء» بنفس أسلوب أيقونات الموارد |
| ic_ui_upgrade | `icons/ui/upgrade.png` | 256×256 | png | نعم | center | أيقونة واجهة «ترقية» بنفس أسلوب أيقونات الموارد |
| ic_ui_train | `icons/ui/train.png` | 256×256 | png | نعم | center | أيقونة واجهة «تدريب» بنفس أسلوب أيقونات الموارد |
| ic_ui_research | `icons/ui/research.png` | 256×256 | png | نعم | center | أيقونة واجهة «بحث» بنفس أسلوب أيقونات الموارد |
| ic_ui_shop | `icons/ui/shop.png` | 256×256 | png | نعم | center | أيقونة واجهة «المتجر» بنفس أسلوب أيقونات الموارد |
| ic_ui_map | `icons/ui/map.png` | 256×256 | png | نعم | center | أيقونة واجهة «خريطة العالم» بنفس أسلوب أيقونات الموارد |
| ic_ui_quests | `icons/ui/quests.png` | 256×256 | png | نعم | center | أيقونة واجهة «المهام» بنفس أسلوب أيقونات الموارد |
| ic_ui_alliance | `icons/ui/alliance.png` | 256×256 | png | نعم | center | أيقونة واجهة «التحالف» بنفس أسلوب أيقونات الموارد |
| ic_ui_events | `icons/ui/events.png` | 256×256 | png | نعم | center | أيقونة واجهة «الأحداث» بنفس أسلوب أيقونات الموارد |
| ic_ui_mail | `icons/ui/mail.png` | 256×256 | png | نعم | center | أيقونة واجهة «الرسائل» بنفس أسلوب أيقونات الموارد |
| ic_ui_bell | `icons/ui/bell.png` | 256×256 | png | نعم | center | أيقونة واجهة «الإشعارات» بنفس أسلوب أيقونات الموارد |
| ic_ui_cart | `icons/ui/cart.png` | 256×256 | png | نعم | center | أيقونة واجهة «السلة» بنفس أسلوب أيقونات الموارد |
| ic_ui_vip | `icons/ui/vip.png` | 256×256 | png | نعم | center | أيقونة واجهة «VIP تاج» بنفس أسلوب أيقونات الموارد |
| ic_ui_speedup | `icons/ui/speedup.png` | 256×256 | png | نعم | center | أيقونة واجهة «تسريع» بنفس أسلوب أيقونات الموارد |
| ic_ui_chat | `icons/ui/chat.png` | 256×256 | png | نعم | center | أيقونة واجهة «محادثة» بنفس أسلوب أيقونات الموارد |
| ic_bld_hq | `icons/buildings/hq.png` | 256×256 | png | نعم | center | أيقونة شارة المبنى «القصر» داخل دائرة داكنة بحد ذهبي |
| ic_bld_treasury | `icons/buildings/treasury.png` | 256×256 | png | نعم | center | أيقونة شارة المبنى «الخزينة» داخل دائرة داكنة بحد ذهبي |
| ic_bld_market | `icons/buildings/market.png` | 256×256 | png | نعم | center | أيقونة شارة المبنى «السوق» داخل دائرة داكنة بحد ذهبي |
| ic_bld_farm | `icons/buildings/farm.png` | 256×256 | png | نعم | center | أيقونة شارة المبنى «المزرعة» داخل دائرة داكنة بحد ذهبي |
| ic_bld_lumberyard | `icons/buildings/lumberyard.png` | 256×256 | png | نعم | center | أيقونة شارة المبنى «الأخشاب» داخل دائرة داكنة بحد ذهبي |
| ic_bld_quarry | `icons/buildings/quarry.png` | 256×256 | png | نعم | center | أيقونة شارة المبنى «المحجر» داخل دائرة داكنة بحد ذهبي |
| ic_bld_mine | `icons/buildings/mine.png` | 256×256 | png | نعم | center | أيقونة شارة المبنى «المنجم» داخل دائرة داكنة بحد ذهبي |
| ic_bld_warehouse | `icons/buildings/warehouse.png` | 256×256 | png | نعم | center | أيقونة شارة المبنى «المستودع» داخل دائرة داكنة بحد ذهبي |
| ic_bld_barracks | `icons/buildings/barracks.png` | 256×256 | png | نعم | center | أيقونة شارة المبنى «الثكنة» داخل دائرة داكنة بحد ذهبي |
| ic_bld_energy_plant | `icons/buildings/energy_plant.png` | 256×256 | png | نعم | center | أيقونة شارة المبنى «الطاقة» داخل دائرة داكنة بحد ذهبي |
| ic_bld_water_well | `icons/buildings/water_well.png` | 256×256 | png | نعم | center | أيقونة شارة المبنى «البئر» داخل دائرة داكنة بحد ذهبي |
| ic_bld_pharmacy | `icons/buildings/pharmacy.png` | 256×256 | png | نعم | center | أيقونة شارة المبنى «الدواء» داخل دائرة داكنة بحد ذهبي |
| ic_bld_research | `icons/buildings/research.png` | 256×256 | png | نعم | center | أيقونة شارة المبنى «الأبحاث» داخل دائرة داكنة بحد ذهبي |
| ic_bld_recruit | `icons/buildings/recruit.png` | 256×256 | png | نعم | center | أيقونة شارة المبنى «التجنيد» داخل دائرة داكنة بحد ذهبي |
| ic_bld_army | `icons/buildings/army.png` | 256×256 | png | نعم | center | أيقونة شارة المبنى «الجيش» داخل دائرة داكنة بحد ذهبي |
| ic_bld_factories | `icons/buildings/factories.png` | 256×256 | png | نعم | center | أيقونة شارة المبنى «المصانع» داخل دائرة داكنة بحد ذهبي |
| ic_troop_infantry | `icons/troops/infantry.png` | 256×256 | png | نعم | center | أيقونة قوات المشاة |
| ic_troop_archer | `icons/troops/archer.png` | 256×256 | png | نعم | center | أيقونة قوات الرماة |
| ic_troop_cavalry | `icons/troops/cavalry.png` | 256×256 | png | نعم | center | أيقونة قوات الفرسان |

## عناصر الواجهة (7)

| المعرّف | الملف | المقاس | الصيغة | شفاف | المرساة | الوصف |
|---|---|---|---|---|---|---|
| ui_label_pill | `ui/label_pill_9slice.png` | 512×128 | png | نعم | center | كبسولة اسم المبنى: داكنة بحد ذهبي، 9-slice (حواف 48px)، بدون أيقونة ولا نص — تُستخدم تسمية HTML فوقها |
| ui_level_badge | `ui/level_badge.png` | 192×192 | png | نعم | center | شارة مستوى دائرية ذهبية-داكنة بإطار مزخرف، مركزها فارغ |
| ui_resource_bar | `ui/resource_bar_9slice.png` | 1024×128 | png | نعم | center | شريط موارد علوي داكن بحد ذهبي، 9-slice |
| ui_button_round | `ui/button_round_gold.png` | 256×256 | png | نعم | center | زر دائري ذهبي كبير (حالة عادية) بإطار معدني وتوهج |
| ui_nav_bar | `ui/nav_bar_9slice.png` | 1024×192 | png | نعم | center | شريط تنقل سفلي داكن بحد ذهبي 9-slice |
| ui_logo | `ui/logo_empirex.png` | 1024×384 | png | نعم | center | شعار EMPIRE X | امباير اكس بحروف ذهبية معدنية (يحترم الهوية) |
| ui_event_banner | `ui/event_banner_art.jpg` | 1024×384 | jpg | لا | center | فن بانر حدث «معركة السيطرة»: فارس وأعلام حمراء (بدون نص) |