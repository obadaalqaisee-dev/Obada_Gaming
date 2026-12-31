extends Node
## Arabic and English strings. KEY: [arabic, english]

const T := {
	"TITLE": ["مدّ الرماد", "ASHTIDE"], "SUBTITLE": ["ليلة النجاة في مرسى نور", "SURVIVE THE NIGHT AT MARSA NOUR"],
	"PLAY": ["ابدأ الليلة", "START THE NIGHT"], "SETTINGS": ["الإعدادات", "SETTINGS"], "QUIT": ["خروج", "QUIT"], "BACK": ["رجوع", "BACK"],
	"RESUME": ["متابعة", "RESUME"], "RESTART": ["إعادة اللعب", "PLAY AGAIN"], "MENU": ["القائمة الرئيسية", "MAIN MENU"], "PAUSED": ["إيقاف مؤقت", "PAUSED"],
	"BEST": ["أفضل نتيجة", "BEST SCORE"], "HOWTO": ["يسار الشاشة: الحركة   •   يمين الشاشة: التصويب   •   ادفع العصا للنهاية: ركض", "Left side: move   •   Right side: aim   •   Push the stick fully: sprint"],
	"HOWTO_PC": ["الحركة: WASD   •   ركض: Shift   •   التصويب: الفأرة   •   إطلاق: الزر الأيسر   •   تدقيق: الزر الأيمن", "WASD: move   •   Shift: sprint   •   Mouse: look   •   Left button: fire   •   Right button: aim"],
	"HOWTO_PC2": ["مراوغة: Space   •   تلقيم: R   •   تبديل السلاح: Q أو العجلة   •   إيقاف مؤقت: Esc   •   ملء الشاشة: F11", "Space: dodge   •   R: reload   •   Q or wheel: switch weapon   •   Esc: pause   •   F11: fullscreen"],
	"LOADING": ["جارٍ التحميل…", "LOADING…"],
	"WPN_PISTOL": ["مسدس الخدمة", "SERVICE PISTOL"], "WPN_RIFLE": ["بندقية العاسوق", "KESTREL RIFLE"], "WPN_SHOTGUN": ["خرطوش الرافعة", "GANTRY SHOTGUN"],
	"WAVE": ["الموجة", "WAVE"], "FINAL_WAVE": ["المدّ الأخير", "THE LAST TIDE"], "REMAINING": ["المتبقي", "LEFT"], "WAVE_CLEAR": ["انحسر المدّ", "THE TIDE RECEDES"], "NEXT_IN": ["المدّ التالي خلال", "NEXT TIDE IN"],
	"RELOAD_HINT_PC": ["اضغط R للتلقيم", "PRESS R TO RELOAD"],
	"RELOAD_HINT": ["أعد التلقيم", "RELOAD"], "NO_AMMO": ["نفدت الذخيرة", "OUT OF AMMO"], "HULK": ["عملاق الرماد", "ASH HULK"],
	"PICK_AMMO": ["ذخيرة", "AMMO"], "PICK_HEALTH": ["إسعاف", "MEDKIT"], "PICK_SHOTGUN": ["حصلت على بندقية خرطوش الرافعة", "GANTRY SHOTGUN ACQUIRED"],
	"PERK_TITLE": ["اختر عتاد النجاة", "CHOOSE YOUR EDGE"],
	"PERK_DAMAGE": ["رصاص ثقيل", "HEAVY ROUNDS"], "PERK_DAMAGE_D": ["ضرر الأسلحة \u200e+25%", "+25% weapon damage"],
	"PERK_RELOAD": ["يد سريعة", "QUICK HANDS"], "PERK_RELOAD_D": ["تلقيم أسرع بنسبة 30%", "Reload 30% faster"],
	"PERK_HEALTH": ["سترة الميناء", "DOCK VEST"], "PERK_HEALTH_D": ["صحة قصوى \u200e+35 وشفاء كامل", "+35 max health, full heal"],
	"PERK_SPEED": ["خطى البحّار", "SEA LEGS"], "PERK_SPEED_D": ["حركة أسرع 12% ومراوغة أسرع", "Move 12% faster, dodge sooner"],
	"PERK_LEECH": ["دفء الجمر", "EMBER WARMTH"], "PERK_LEECH_D": ["إصابة الرأس القاتلة تعيد 6 صحة", "Headshot kills restore 6 health"],
	"PERK_MAG": ["مخازن موسّعة", "DEEP MAGS"], "PERK_MAG_D": ["سعة المخزن \u200e+40%", "+40% magazine size"],
	"PERK_BLAST": ["وقود متفجر", "VOLATILE FUEL"], "PERK_BLAST_D": ["انفجار البراميل أوسع وأقوى 60%", "Barrel blasts 60% bigger and stronger"],
	"OBJ_SURVIVE": ["اصمد حتى تصل القاطرة نور-7", "Hold out until the tug NOUR-7 arrives"], "OBJ_BOARD": ["اركض إلى القاطرة عند الرصيف!", "Run to the tug at the quay!"],
	"NORA": ["نورا", "NORA"],
	"SAY_INTRO_1": ["ليث؟ المنارة ما زالت تدور، إذن أنت حيّ. القاطرة نور-7 في الطريق إليك.", "Layth? The light is still turning, so you're alive. Tug NOUR-7 is on its way."],
	"SAY_INTRO_2": ["الرماد يدخل مع المدّ، والرماديون معه. اصمد خمس موجات، ولا تبتعد عن الضوء.", "The ash comes in with the tide, and the Ashen come with it. Hold for five waves. Stay in the light."],
	"SAY_1": ["البراميل الحمراء مليئة بالوقود. اجعلهم يقتربون منها.", "Those red barrels are full of fuel. Let them get close."],
	"SAY_2": ["بعضهم يركض الآن! راوغ ولا تدعهم يحاصرونك.", "Some of them are running now! Dodge, and don't get boxed in."],
	"SAY_3": ["تركوا بندقية خرطوش في الصندوق قرب المولّد. خذها.", "There's a shotgun in the crate by the generator. Take it."],
	"SAY_4": ["شيء ضخم يتحرك في المستودع… صوّب على رأسه.", "Something huge is moving in the warehouse… go for the head."],
	"SAY_5": ["أراك من البحر! هذا آخر مدّ، ثم نخرجك من هنا.", "I can see you from the water! One last tide and you're out of there."],
	"SAY_BOAT": ["نحن عند الرصيف! اركض يا ليث، الآن!", "We're at the quay! Run, Layth, now!"],
	"WIN": ["نجوت", "YOU MADE IT"], "WIN_D": ["المنارة تبتعد خلفك، ومرسى نور يغيب في الرماد.", "The light falls behind you as Marsa Nour sinks into the ash."],
	"LOSE": ["ابتلعك الرماد", "TAKEN BY THE ASH"], "LOSE_D": ["المنارة ما زالت تدور. حاول مرة أخرى.", "The light is still turning. Try again."],
	"SCORE": ["النتيجة", "SCORE"], "KILLS": ["قضيت على", "KILLS"], "HEADSHOTS": ["إصابات الرأس", "HEADSHOTS"], "ACCURACY": ["الدقة", "ACCURACY"], "TIME": ["الزمن", "TIME"], "NEW_BEST": ["رقم قياسي جديد!", "NEW BEST!"],
	"S_QUALITY": ["جودة الرسوم", "Graphics quality"], "Q_low": ["منخفضة", "Low"], "Q_medium": ["متوسطة", "Medium"], "Q_high": ["عالية", "High"], "Q_ultra": ["فائقة", "Ultra"],
	"S_RES": ["دقة العرض ثلاثي الأبعاد", "3D resolution"], "RES_AUTO": ["تلقائي", "Auto"], "S_FPS": ["حد الإطارات", "Frame rate cap"], "S_ADAPT": ["دقة تكيّفية لثبات الأداء والحرارة", "Adaptive resolution (steady and cooler)"],
	"S_4K_WARN": ["4K يستهلك البطارية ويرفع الحرارة؛ أبقِ الدقة التكيّفية مفعّلة.", "4K drains the battery and heats the phone; keep adaptive resolution on."],
	"S_FULL": ["ملء الشاشة", "Fullscreen"], "S_VSYNC": ["المزامنة العمودية", "V-Sync"], "FPS_FREE": ["بلا حد", "Unlimited"],
	"S_ADAPT_PC": ["دقة تكيّفية للحفاظ على 60 إطارًا", "Adaptive resolution (holds 60 FPS)"],
	"S_4K_WARN_PC": ["4K يحتاج بطاقة رسومية قوية؛ أبقِ الدقة التكيّفية مفعّلة.", "4K needs a strong graphics card; keep adaptive resolution on."],
	"S_BRIGHT": ["السطوع", "Brightness"],
	"S_SENS": ["حساسية التصويب", "Aim sensitivity"], "S_AUTO": ["إطلاق تلقائي عند التصويب", "Auto-fire on target"], "S_ASSIST": ["مساعد التصويب", "Aim assist"], "S_VIB": ["الاهتزاز", "Vibration"], "S_INV": ["عكس المحور العمودي", "Invert Y"],
	"S_SHOWFPS": ["إظهار عدّاد الإطارات", "Show FPS"], "S_MUSIC": ["الموسيقى", "Music"], "S_SFX": ["المؤثرات", "Effects"], "S_LANG": ["اللغة", "Language"], "ON": ["مفعّل", "On"], "OFF": ["معطّل", "Off"],
}


func _enter_tree() -> void:
	for i in 2:
		var t := Translation.new()
		t.locale = ["ar", "en"][i]
		for k: String in T:
			t.add_message(k, T[k][i])
		TranslationServer.add_translation(t)


func rtl() -> bool:
	return TranslationServer.get_locale().begins_with("ar")
