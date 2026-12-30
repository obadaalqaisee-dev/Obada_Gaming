extends Node
## Arabic and English strings. KEY: [arabic, english]

const T := {
	"TITLE": ["WRATH", "WRATH"], "SUBTITLE": ["ZOMBIE CAPITAL", "ZOMBIE CAPITAL"],
	"PLAY": ["ابدأ الليلة", "START THE NIGHT"], "SETTINGS": ["الإعدادات", "SETTINGS"], "QUIT": ["خروج", "QUIT"], "BACK": ["رجوع", "BACK"],
	"RESUME": ["متابعة", "RESUME"], "RESTART": ["إعادة اللعب", "PLAY AGAIN"], "MENU": ["القائمة الرئيسية", "MAIN MENU"], "PAUSED": ["إيقاف مؤقت", "PAUSED"],
	"BEST": ["أفضل نتيجة", "BEST SCORE"], "HOWTO": ["يسار الشاشة: الحركة   •   يمين الشاشة: التصويب   •   ادفع العصا للنهاية: ركض", "Left side: move   •   Right side: aim   •   Push the stick fully: sprint"],
	"LOADING": ["جارٍ التحميل…", "LOADING…"],
	"WPN_PISTOL": ["مسدس الخدمة", "SERVICE PISTOL"], "WPN_RIFLE": ["بندقية العاسوق", "KESTREL RIFLE"], "WPN_SHOTGUN": ["خرطوش الرافعة", "GANTRY SHOTGUN"],
	"WAVE": ["الموجة", "WAVE"], "FINAL_WAVE": ["المدّ الأخير", "THE LAST TIDE"], "REMAINING": ["المتبقي", "LEFT"], "WAVE_CLEAR": ["انحسر المدّ", "THE TIDE RECEDES"], "NEXT_IN": ["المدّ التالي خلال", "NEXT TIDE IN"],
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
	"SAY_INTRO_1": ["{hero}؟ المنارة ما زالت تدور، إذن أنت حيّ. القاطرة نور-7 في الطريق إليك.", "{hero}? The light is still turning, so you're alive. Tug NOUR-7 is on its way."],
	"SAY_INTRO_2": ["الرماد يدخل مع المدّ، والرماديون معه. اصمد خمس موجات، ولا تبتعد عن الضوء.", "The ash comes in with the tide, and the Ashen come with it. Hold for five waves. Stay in the light."],
	"SAY_1": ["البراميل الحمراء مليئة بالوقود. اجعلهم يقتربون منها.", "Those red barrels are full of fuel. Let them get close."],
	"SAY_2": ["بعضهم يركض الآن! راوغ ولا تدعهم يحاصرونك.", "Some of them are running now! Dodge, and don't get boxed in."],
	"SAY_3": ["تركوا بندقية خرطوش في الصندوق قرب المولّد. خذها.", "There's a shotgun in the crate by the generator. Take it."],
	"SAY_4": ["شيء ضخم يتحرك في المستودع… صوّب على رأسه.", "Something huge is moving in the warehouse… go for the head."],
	"SAY_5": ["أراك من البحر! هذا آخر مدّ، ثم نخرجك من هنا.", "I can see you from the water! One last tide and you're out of there."],
	"SAY_BOAT": ["نحن عند الرصيف! اركض يا {hero}، الآن!", "We're at the quay! Run, {hero}, now!"],
	"WIN": ["نجوت", "YOU MADE IT"], "WIN_D": ["المنارة تبتعد خلفك، ومرسى نور يغيب في الرماد.", "The light falls behind you as Marsa Nour sinks into the ash."],
	"LOSE": ["ابتلعك الرماد", "TAKEN BY THE ASH"], "LOSE_D": ["المنارة ما زالت تدور. حاول مرة أخرى.", "The light is still turning. Try again."],
	"SCORE": ["النتيجة", "SCORE"], "KILLS": ["قضيت على", "KILLS"], "HEADSHOTS": ["إصابات الرأس", "HEADSHOTS"], "ACCURACY": ["الدقة", "ACCURACY"], "TIME": ["الزمن", "TIME"], "NEW_BEST": ["رقم قياسي جديد!", "NEW BEST!"],
	"S_QUALITY": ["جودة الرسوم", "Graphics quality"], "Q_low": ["منخفضة", "Low"], "Q_medium": ["متوسطة", "Medium"], "Q_high": ["عالية", "High"], "Q_ultra": ["فائقة", "Ultra"],
	"S_RES": ["دقة العرض ثلاثي الأبعاد", "3D resolution"], "RES_AUTO": ["تلقائي", "Auto"], "S_FPS": ["حد الإطارات", "Frame rate cap"], "S_ADAPT": ["دقة تكيّفية لثبات الأداء والحرارة", "Adaptive resolution (steady and cooler)"],
	"S_4K_WARN": ["4K يستهلك البطارية ويرفع الحرارة؛ أبقِ الدقة التكيّفية مفعّلة.", "4K drains the battery and heats the phone; keep adaptive resolution on."],
	"S_BRIGHT": ["السطوع", "Brightness"],
	"S_SENS": ["حساسية التصويب", "Aim sensitivity"], "S_AUTO": ["إطلاق تلقائي عند التصويب", "Auto-fire on target"], "S_ASSIST": ["مساعد التصويب", "Aim assist"], "S_VIB": ["الاهتزاز", "Vibration"], "S_INV": ["عكس المحور العمودي", "Invert Y"],
	"S_SHOWFPS": ["إظهار عدّاد الإطارات", "Show FPS"], "S_MUSIC": ["الموسيقى", "Music"], "S_SFX": ["المؤثرات", "Effects"], "S_LANG": ["اللغة", "Language"], "ON": ["مفعّل", "On"], "OFF": ["معطّل", "Off"],
	"ROOMS": ["الرومات", "ROOMS"], "QUICK": ["لعب سريع", "QUICK PLAY"], "ROOM_TITLE": ["روم محلي", "LOCAL ROOM"], "ROOM_NOTE": ["ضد البوتات على هذا الجهاز، بلا إنترنت.", "Against bots on this device. No internet needed."],
	"R_MODE": ["الطور", "Mode"], "R_MAP": ["الخريطة", "Map"], "R_SKILL": ["مستوى البوتات", "Bot skill"], "R_MATES": ["زملاؤك", "Teammates"], "R_FOES": ["الخصوم", "Opponents"], "R_TIME": ["المدة (دقائق)", "Minutes"], "R_LIMIT": ["نقاط الفوز", "Score to win"], "R_TEAM": ["فريقك", "Your crew"],
	"R_SOLO": ["وحدك", "Solo"], "START_MATCH": ["ابدأ المباراة", "START MATCH"], "ROOM_BACK": ["الروم", "ROOM"], "LEAVE_ROOM": ["مغادرة الروم", "LEAVE ROOM"],
	"SKILL_easy": ["سهل", "Easy"], "SKILL_normal": ["متوسط", "Normal"], "SKILL_hard": ["صعب", "Hard"],
	"MODE_TDM": ["مباراة فرق", "Team clash"], "MODE_TDM_D": ["أسقط خصومك. أول فريق يبلغ الحد يفوز.", "Drop your opponents. First crew to the limit wins."],
	"MODE_DOM": ["الاستحواذ", "Hold the quay"], "MODE_DOM_D": ["سيطر على المناطق أ وب وج. كل منطقة لك تكسبك نقاطًا.", "Take zones A, B and C. Every zone you hold pays points."],
	"MAP_QUAY7": ["الرصيف السابع", "Quay 7"], "POINT_A": ["أ", "A"], "POINT_B": ["ب", "B"], "POINT_C": ["ج", "C"],
	"TEAM_0": ["حرّاس المنارة", "LIGHT KEEPERS"], "TEAM_1": ["تجّار الجمر", "EMBER TRADERS"], "YOU": ["أنت", "YOU"], "LAYTH": ["ليث", "Layth"], "BOT": ["بوت", "BOT"],
	"BOT_SALIM": ["سليم", "Salim"], "BOT_HALA": ["هالة", "Hala"], "BOT_IDRIS": ["إدريس", "Idris"], "BOT_RIMA": ["ريما", "Rima"], "BOT_KASIR": ["كاسر", "Kasir"], "BOT_WARDA": ["وردة", "Warda"], "BOT_JABER": ["جابر", "Jaber"], "BOT_ZUBAYDA": ["زبيدة", "Zubayda"],
	"GO": ["انطلق!", "GO!"], "RESPAWN_IN": ["تعود خلال", "Back in"], "KILLED_BY": ["أسقطك", "Dropped by"], "SHIELDED": ["محميّ حتى تطلق النار", "Protected until you fire"],
	"ZONE_WON": ["سيطرتم على المنطقة", "Zone taken:"], "ZONE_LOST": ["خسرتم المنطقة", "Zone lost:"], "ZONE_FOE": ["سيطر الخصم على المنطقة", "Enemy took zone"], "TAKING": ["جارٍ الاحتلال", "Taking zone"], "CONTESTED": ["متنازع عليها", "Contested"], "HOLDING": ["المنطقة لكم", "Zone held"], "LOSING": ["الخصم ينتزعها!", "Enemy is taking it!"],
	"A_WIN": ["فاز فريقك", "YOUR CREW WINS"], "A_LOSE": ["خسر فريقك", "YOUR CREW LOSES"], "A_DRAW": ["تعادل", "DRAW"], "BY_LIMIT": ["بلوغ حد النقاط", "Score limit reached"], "BY_TIME": ["انتهاء الوقت", "Time ran out"],
	"C_NAME": ["اللاعب", "Player"], "C_K": ["إسقاط", "Kills"], "C_D": ["سقوط", "Deaths"], "C_A": ["مساعدة", "Assists"], "C_Z": ["مناطق", "Zones"], "C_P": ["نقاط", "Points"],
	"PRESENTS": ["من رماد البحر", "OUT OF THE ASH"], "SKIP": ["المس للتخطي", "Tap to skip"], "CREDITS": ["التراخيص", "CREDITS"],
	"S_SHAKE": ["اهتزاز الكاميرا", "Camera shake"], "S_CALM": ["تخفيف المفاجآت والاهتزاز", "Soften scares and shake"], "S_BUTTONS": ["حجم أزرار اللمس", "Touch button size"], "S_MUTE": ["كتم كل الأصوات", "Mute all sound"], "S_INTRO": ["الافتتاحية عند التشغيل", "Opening at launch"], "S_REPLAY": ["شاهد الافتتاحية", "WATCH OPENING"],
	"HERO_FARIS": ["عبادة", "Obada"], "HERO_ZIAD": ["يونس", "Younis"], "R_HERO": ["شخصيتك", "Your survivor"],
	"Q_1": ["أخي كان خلف البوابة يا يونس. سمعتَه ينادي… وأغلقتَها.", "My brother was behind that gate, Younis. You heard him call. And you shut it."],
	"Q_2": ["كان خلفه مئة منهم. لو فتحتُ، لما بقي أحد هنا ليلومني.", "There were a hundred of them behind him. If I'd opened it, nobody would be left to blame me."],
	"Q_3": ["وعدنا كان أن نخرج معًا. كلّنا!", "We swore we'd walk out together. All of us!"],
	"Q_4": ["هناك ما لم أقله لك يا عبادة… ولن تسامحني إن قلته.", "There's something I never told you, Obada. You won't forgive me if I do."],
	"Q_5": ["إذن خذ وقودك ومن يشبهك. المنارة لي، ومن بقي حيًّا سأجده.", "Then take your fuel, and whoever thinks like you. The light is mine. I'll find who's still alive."],
	"Q_6": ["والرصيف لي. إن عبرتَه… فلن أراك صديقًا.", "And the quay is mine. Cross it, and I won't see a friend."],
	"Q_CARD": ["بعد أربعين يومًا", "FORTY DAYS LATER"], "S_STORY": ["شاهد القصة", "WATCH THE STORY"],
	"SPITTER_SAY": ["ترى ذاك الذي يقف بعيدًا؟ يقذف الجمر. تحرّك حين ينتفخ حلقه.", "See the one hanging back? It throws embers. Move when its throat lights up."],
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
