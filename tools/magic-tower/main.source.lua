local SAVE_FILE = "save.json"
local SAVE_VERSION = 10
local GRID_WIDTH = 11
local GRID_HEIGHT = 11
local CELL_COUNT = GRID_WIDTH * GRID_HEIGHT
local CELL_SIZE = 52
local CELL_GAP = 2
local BOARD_SIZE = GRID_WIDTH * CELL_SIZE
    + (GRID_WIDTH - 1) * CELL_GAP
local UNDO_LIMIT = 10
local FULL_REFRESH_STEPS = 25

local ECONOMY = {
    {
        max_floor = 12,
        atk_cost = 24,
        def_cost = 24,
        hp_cost = 18,
        hp_gain = 300,
        small_gold = 20,
        large_gold = 50,
    },
    {
        max_floor = 24,
        atk_cost = 80,
        def_cost = 80,
        hp_cost = 64,
        hp_gain = 500,
        small_gold = 45,
        large_gold = 85,
    },
    {
        max_floor = 36,
        atk_cost = 96,
        def_cost = 96,
        hp_cost = 76,
        hp_gain = 700,
        small_gold = 70,
        large_gold = 130,
    },
    {
        max_floor = 48,
        atk_cost = 128,
        def_cost = 128,
        hp_cost = 100,
        hp_gain = 900,
        small_gold = 95,
        large_gold = 175,
    },
    {
        max_floor = 60,
        atk_cost = 160,
        def_cost = 160,
        hp_cost = 125,
        hp_gain = 1200,
        small_gold = 125,
        large_gold = 230,
    },
    {
        max_floor = 70,
        atk_cost = 200,
        def_cost = 200,
        hp_cost = 156,
        hp_gain = 1500,
        small_gold = 155,
        large_gold = 285,
    },
    {
        max_floor = 84,
        atk_cost = 244,
        def_cost = 244,
        hp_cost = 190,
        hp_gain = 1800,
        small_gold = 190,
        large_gold = 350,
    },
    {
        max_floor = 100,
        atk_cost = 296,
        def_cost = 296,
        hp_cost = 232,
        hp_gain = 2200,
        small_gold = 230,
        large_gold = 430,
    },
}

local TOWER_ORDER = {"copper", "mirror", "gear", "sundial", "oath"}

local TOWERS = {
    copper = {
        name = "铜锁旧塔",
        ordinal = "01",
        planned_floors = 70,
        built_floors = 70,
        available = true,
        tagline = "钥锁与成长",
        description = "用有限的钥匙打开正确的门，在取舍中登上塔顶。",
        final_boss = "Z",
        completion_title = "铜锁旧塔通关",
        completion_subtitle = "铜锁旧塔 · 70 层",
        completion_line = "万锁之王倒下，光门为你打开。",
        completion_body = "这是五座原创塔篇中的第一座完整古塔。后续四塔会分别加入潮印、机关、蓄火与誓约；钥匙、战斗与成长仍保持经典魔塔的玩法。",
    },
    mirror = {
        name = "镜潮塔",
        ordinal = "02",
        planned_floors = 100,
        built_floors = 100,
        available = true,
        tagline = "潮印与镜像",
        description = "用潮眼切换低潮与高潮，让浅滩、镜桥和镜门依次接通。",
        final_boss = "Q",
        completion_title = "镜潮塔通关",
        completion_subtitle = "镜潮塔 · 100 层",
        completion_line = "潮汐主宰退去，镜海重归平静。",
        completion_body = "这是五座原创塔篇中的第二座完整古塔。潮眼、浅滩、镜桥、潮印与镜门贯穿百层，而钥匙、战斗与成长仍保持经典魔塔的玩法。",
    },
    gear = {
        name = "机枢堡",
        ordinal = "03",
        planned_floors = 70,
        built_floors = 70,
        available = true,
        tagline = "推移与联动",
        description = "推动机关箱，借轨道和压板重新接通被封住的区域。",
        final_boss = "w",
        completion_title = "机枢堡通关",
        completion_subtitle = "机枢堡 · 70 层",
        completion_line = "千齿机王停转，联动闸尽数打开。",
        completion_body = "这是五座原创塔篇中的第三座完整堡垒。机关箱、压力板与联动闸贯穿七十层，钥匙门、战斗与成长仍保持经典魔塔的玩法。",
    },
    sundial = {
        name = "晷火塔",
        ordinal = "04",
        planned_floors = 80,
        built_floors = 80,
        available = true,
        tagline = "蓄火与破境",
        description = "让每次战斗与选择积累晷火，达到门槛后突破结界。",
        final_boss = "x",
        completion_title = "晷火塔通关",
        completion_subtitle = "晷火塔 · 80 层",
        completion_line = "永昼之王倒下，晷火结界尽数化作石阶。",
        completion_body = "这是五座原创塔篇中的第四座完整古塔。战斗蓄火、火种拾取、分段门槛与破境贯穿八十层，而钥匙、战斗与成长仍保持经典魔塔的玩法。",
    },
    oath = {
        name = "双誓殿",
        ordinal = "05",
        planned_floors = 80,
        built_floors = 80,
        available = true,
        tagline = "剑誓与盾誓",
        description = "在关键节点选择永久誓约，走出不同的成长路线。",
        final_boss = "m",
        completion_title = "双誓殿通关",
        completion_subtitle = "双誓殿 · 80 层",
        completion_line = "永誓之王退去，祭坛亮起新的誓纹。",
        completion_body = "这是五座原创塔篇中的第五座完整古殿。双誓碑、剑誓与盾誓、剑盾誓门贯穿八十层，而钥匙、战斗与成长仍保持经典魔塔的玩法。",
    },
}

local ENEMIES = {
    ["1"] = {name = "苔团", hp = 20, atk = 8, def = 0, gold = 5},
    ["2"] = {name = "盲眼蝠", hp = 36, atk = 12, def = 2, gold = 8},
    ["3"] = {name = "砂岩俑", hp = 55, atk = 16, def = 4, gold = 12},
    ["4"] = {name = "骨笛手", hp = 85, atk = 22, def = 7, gold = 18},
    ["5"] = {name = "铁甲虫", hp = 120, atk = 28, def = 10, gold = 26},
    ["6"] = {name = "灰袍术士", hp = 170, atk = 36, def = 14, gold = 36},
    ["7"] = {name = "熔角兽", hp = 230, atk = 46, def = 18, gold = 50},
    ["8"] = {name = "霜骸骑士", hp = 310, atk = 58, def = 24, gold = 70},
    ["9"] = {name = "镜影侍从", hp = 420, atk = 72, def = 32, gold = 100},
    ["0"] = {name = "塔心守卫", hp = 650, atk = 90, def = 40, gold = 200},
    ["A"] = {name = "锁链魔犬", hp = 760, atk = 100, def = 32, gold = 38},
    ["C"] = {name = "铜甲卫", hp = 850, atk = 126, def = 52, gold = 48},
    ["D"] = {name = "刻印法师", hp = 950, atk = 155, def = 72, gold = 56},
    ["E"] = {name = "熔炉巨像", hp = 1050, atk = 188, def = 94, gold = 66},
    ["F"] = {name = "无面骑士", hp = 1160, atk = 222, def = 116, gold = 78},
    ["H"] = {name = "旧王祭司", hp = 1280, atk = 258, def = 140, gold = 92},
    ["J"] = {name = "赤铜龙兽", hp = 1400, atk = 296, def = 164, gold = 108},
    ["K"] = {name = "断桥魔像", hp = 1530, atk = 336, def = 190, gold = 126},
    ["L"] = {name = "塔冠剑卫", hp = 1660, atk = 378, def = 216, gold = 146},
    ["M"] = {name = "锁狱典狱长", hp = 1800, atk = 422, def = 244, gold = 168},
    ["N"] = {name = "万象锁灵", hp = 1950, atk = 468, def = 274, gold = 192},
    ["Z"] = {name = "万锁之王", hp = 1900, atk = 560, def = 330, gold = 1200},
    ["X"] = {name = "镜潮守卫", hp = 650, atk = 95, def = 36, gold = 250},
    ["P"] = {name = "潮镜守卫", hp = 2200, atk = 560, def = 350, gold = 140},
    ["U"] = {name = "深渊镜灵", hp = 2350, atk = 615, def = 390, gold = 170},
    ["V"] = {name = "潮汐巨像", hp = 2500, atk = 660, def = 425, gold = 200},
    ["O"] = {name = "镜海祭司", hp = 2650, atk = 700, def = 460, gold = 230},
    ["Q"] = {name = "潮汐主宰", hp = 5200, atk = 900, def = 560, gold = 3000},
    ["z"] = {name = "机枢领主", hp = 760, atk = 115, def = 34, gold = 260},
    ["w"] = {name = "千齿机王", hp = 1900, atk = 540, def = 330, gold = 1400},
    ["v"] = {name = "晷火守卫", hp = 900, atk = 155, def = 52, gold = 260},
    ["s"] = {name = "烬甲卫", hp = 2100, atk = 505, def = 295, gold = 160},
    ["t"] = {name = "日晷祭司", hp = 2250, atk = 545, def = 330, gold = 180},
    ["u"] = {name = "熔光巨像", hp = 2420, atk = 590, def = 365, gold = 205},
    ["o"] = {name = "永昼戍卫", hp = 2600, atk = 635, def = 400, gold = 235},
    ["x"] = {name = "永昼之王", hp = 4200, atk = 760, def = 470, gold = 3000},
    ["l"] = {name = "双誓守卫", hp = 1500, atk = 175, def = 60, gold = 340},
    ["&"] = {name = "誓约骑士", hp = 2400, atk = 610, def = 330, gold = 180},
    ["!"] = {name = "圣誓祭司", hp = 2600, atk = 660, def = 370, gold = 200},
    ["+"] = {name = "双誓巨像", hp = 2900, atk = 720, def = 410, gold = 230},
    ["m"] = {name = "永誓之王", hp = 5000, atk = 820, def = 480, gold = 3200},
}

TOWERS.copper.floor_count = 70
TOWERS.copper.map_blob = "######^AGA@.y..1...##.#.#.#.#.##...#..^ALA^AWHY..^AsLh..2^AWC^BbA^BCA....a>^BtG^B5G<.2.y.#^A3C^B5Ca^B7C#.#.Y^AaA#...y.#.3.^BdB^ClDg^C7D^B5K#^B5V.b#^CwD^DkB#.3..#..d^C7BB^AhMa..#..2^A3J.h.#.g.^DyB#...^B5W2#4^B5Ldy.#..a^E0BY^CaMh..#..y^B5K1^B5lg..#.G^CzC^HkDS^HOD^G1B^G4A3^HOE^IQDa..#^EeA^Frny.#.d^JdB^FuD.3.#..4^DyK^GOC#.y.^ETE2.#.5^BCF^FrD#^FrXh^FVD^KSB.##..4r#...d^BHC^KqDR^F2O5^HZC^HvG^Hkbr^B5F^DyE5.#.6^ImAb^JdE^DyE^HkA^J-C^CPD^Dymgy^B5G^KfCS.Y^LWB^JSK^CPA^LLG5.Y..7^Dyrb^DyH^NXB7^NPar..#..6^OGF8^LsD^NPhy^OyD^DyLa^BjD^SOA8..#.y7.##.b^AWE.h.Y.^MYD^Hkkh^B5Par^HDO^GMH#...0^RBN^OcA^RBby..#0.A^KUP^AWCY^Q2Fd^WWCa^SvDd.#..g.##h^AsFy..#a^S6Y^GXCa.h....yy###Y^ZJD....A^G4Ea..h^YMC^AnA.0#..^VfC^YdAd##.A..G^UzZS#.Ay.##.y0g..da.^B5L^aTC...d^aeA^B2C#^BuE.##.a^ALEA.hh^WsZ^BYD##.a.##d##A##.0^boAG.d.a^KqE^AsF.^bVDhA^S0D^c7A##yh^YnA^cXUgah.yyA^E_E#Y##h^CPH^D9Ha^DyD####d##d^d7BY^AsIA...0^aeXdC^RBNA^ORE^JdECa.h^dDBy^UdL^ORL..#.hG^Jde.##d^VqIh^LWJA..#h.C^hsAg#.##C##.Sy^ClG^LsGaa^LWby^iuEyC^K0G#..ah..CA^HkI^L3FC.#.Gh^aTB^LWEd^MDA^NPYA^bKBd.Y^BCB^gJA..##h.y^XNC^LNFC..^hsDa^gqE.C^Uzky^EpEyh^VqG^CEBG^PpE^EIH^eQFaA^CJA#..dC^CEDd^j7ZSy....y^QyE^okChh^emF^RMCD.a..D^AsJC.d.Y.d^MCIg^poA^ntWd#.aD^KqL^LAC.##.YG^UPA^KJH^n4J.D^gJKd#..C^PIVC.#h^kyCh^hAJ^RPAbB^hWIa^hsKD^B5Oa^pmb.#.bdd##.h.a...b.###B^WsH^S6CC.h...D^u4B^AkB^UzG^eOAD.##.G^Frbb^e8E^jlE^tuAD.##C^cBB^CPDB^Y7A^I8Aa##..ag#h^ovAD^KfH^Dyb.E.E^WAE#h^ALEa^ulA..D^n4B^XYHb^yBC...#^v9C..B.G^zDC^WsW.....b^WAGb^IbA...DB^WsJhE^RBC^2ABg##Eaah....^AsI^XCC^Uzh^zDDD.d^LbA#E##.B^flB^e8EE##.#E^2fAG^fzA^0FFd^kcC^21X..#g^08E^KyAhS..#D^XCD^LWDb.#h^GXD#^O6A.^ImF^ClB.#^CKAE^08YE#.a^P_B^1-ED.#.E^BNJ^lTB^ClJb...^TgA^33Gd^QKB^6nVF^qSK^LWB^4jCbb.#..E^jwD^LWBg.^xrBh...BF..a^ebA^XjD..#.^aeZ.F^hWEb^GiA^y7Fa^j7HF^aIB##^SbA^IFA.h^LLH^A3D^LWXb..bhSd^-6EB^BjB^xKD^_VCah.E.^7_A^XYJ^LWM^oYAF^8gVF.b.d^SvA^B5I^5_A^j7HF.G.^d6A^j7F^_8Ba^N7IE^qzA^rfaa^WAMh#..F^__BR^_5AE^_mAg^MxB^XdA^_8AF^5aA##r^xKp^_8C.r..r^_FCR^tYC^oyA^s0BGHH^AfF##^d4A^iCE^PTB^I8B^vReh...RH^8VBr^1-DrSr#...F^CPL^99Cd..#..H.##ag^9BE^dZA^RBVr.a^R9A#rr..R^BCA^d6G^dvB^w_D^EIA^8gAh.##.H^-vA^XNB^8aCH..#d.F^tYV...dr^FgE^YaB.H...R^YwA^zOEH^ntD^LWMR^WsJh^LWZr.a.r^0QG^hACh..d^BNIF..HH^B5RR^knM...G^-ZVJ^jPLJ^_QEg##.##S^LWBa^-OA^-kJhH^uaLd^6yC^tYaa..H^_mAr^W3A^LWG^hLB^08Fh^_mDR^21Dh^tYC^3WBJ.J^nte^LAB..#.J..##r^-OAga^ALA^JdNJ..^8wA^-6A^82BH^4wA^oZF^4ui^iCBG^WLA^USG^4uPJ^-OBa.#^MNAd.r.R^9MBJ.a^iCYSrrd^KqU^FYE#g^YwAJ^Q6B^UzDH^RiD^WsK.J^-ZUha.#Gda.##K^fdBh##.K^4uDr^UzE^tYR..J^AsU^j7mh^dOC^-vCy^6nBdy^jlL.##.hdJ^CqA^7TAK##g^tYeK..#J^7eNh^BNBa^8gEh^TFE.##y^8gDh.#.d.K^ClH^82A^PIW^T8FS..Y..J.##yy..#dK..##gd.y^21H#Y^21A^zkD.^LLA^lpBYK^4uhh^wpE##^ExD^iCF^dZAK^8gI^RlA^tYG^t5Ad...Y.G##y^e5A^pmV^3WAd.##L^jwF##h^4rB.....L^70Dy^ClHh^B5F^NXA...YS^21B^vRb^2fE.^xHBa...#^BuAG^HkE...y^tCJK^-DBhL^JzM^Frbd^bgC^6nF^NPEy^B5HL^NPOSL^5EBg^vRF^hhB^xKay^4uA..y.dh^_4D^ZnE^l_A^08E^AgE^4uAh.G.##^JmB..##.KL.L^-ZXL.S#..ay##h.y^6RC^BYH^_bAg^21Bh..L^LeE###^XsB^iNA^kqB^3hDK^08aGh##y.y.Y^rUB^_8Ah.##.y^iCE^EHAY###aL^-6AM^_FE^ALAh^1HC^7IB^-ZVMy..yS^4uFY##.^LsAL^rfJ^vcBa^_mEh^8rAdh..Y^5aHM^EfB^FrW.#.M^WAM^Q2C.^S6E^yiA^AsEh##a^TQKM^r1EG#..d^-ZVrd#.a.h^-RB^WAC^0bA^tYI^SkA^fzA##.#L^_NAS..#..M^6fAM^tYj^ovAr.^LWBr^94A^b6E.d.M.L^K1A^LWF^tYE^h3F.h#.Ma^ulCh^-ZZrd#...S^NPB.N.r^B5HMhh.N^j7Ha^_5E^j7E...##^EnB^21Dhd^pmWa.^KDA^jEA.NN.##..rr^69J^lpD^tYBM.^6LA#d..a^vGBG^6nK^-ZXa^XbA^_0AM^_8AN^YlG....hd^0mAS^6yD^eYE....N^1zD.rR^P0D.#h^cXXdr.d^vRF.^pbBah^2tB^MjFN^u7B^6nFaN^RZB^6nJ^4uf.d^jlB^YlB^0bFd^4uEaM..#N^pFA^5aES^4YB^5wAg^ExCh..#h^6nah^BNHa^uPBN^NPE^pxCN^IQD^vRF^S6Ea^7pEr^PIA^4ufr.hS^3sB^tNAM.N^tuC^SvFR^0bB^KUHg^iCAh..#.N^iCD^DyYh^JdG^iCO^_cB^_8Ad^FVD^4wA^uEB.#.r##Z..a.^tYDh^gJL"
TOWERS.copper.title_blob = "门厅|锁廊|石仓|回阶|行商驿站|双钥井|赤铜熔厅|镜桥|守卫室|上层回廊|塔主前厅|塔心|锁匠工坊|铜屑回廊|簧片井|杠杆厅|闭锁库|合页廊|铸齿室|守钥台|镜面栈桥|倒影门|银潮阶|双镜室|水面厅|涟漪库|明暗廊|反光井|镜心台|镜潮守卫|余火前厅|风箱室|炭屑道|熔流桥|铸像间|赤铁阶|炎槽厅|火舌廊|热浪井|熔炉守卫|旧王石阶|仪仗廊|缄默厅|冠冕库|旧徽室|长夜阶|王庭井|铜门十字|王座外廊|无冕卫士|停钟广场|倒转梯|失刻钟室|长针廊|静秒库|午夜桥|回拨井|残响厅|最后刻度|钟心守卫|万锁前庭|百钥廊|连环井|断钥阶|黑铜厅|终门廊|塔冠回廊|王座前厅|万锁之扉|铜锁塔心"
TOWERS.copper.hint_first = "点格子可先查看信息；黄钥匙正好打开一扇黄门。|别急着开每一扇门，先看清门后的补给与怪物。|蓝钥匙能打开蓝门；石头里的属性是永久成长。|可选房间会消耗钥匙，但也会提供继续向上的本钱。|踩到行商即可用金币强化攻击、防御或生命。|有些门只是捷径。先决定这次要把钥匙留给哪一边。|红钥匙在守卫身后，红门后是通往上层的主路。|蓝门与红门任选其一；开锁前先比较两边怪物的损耗。|行商再次出现，挑战更强守卫前先整理属性。|霜骸骑士守着主路；足够的防御会显著减少损血。|塔顶就在眼前，用行商和备用药水做好最后准备。|塔心守卫挡在出口前；击败它后踏入光门继续向上。"

TOWERS.mirror.floor_count = 100
TOWERS.mirror.map_blob = "######^AGA<WT.#2.a.##.##.#^AIB.1.#..2^AWBI^AeBh..#d..^AsJWd.#..g.##h^AsB~##....#a..>^BtG^B5H..WT.a..##..d...2..####~^CeC...a.3^BuA.h...T^AsA.....^AsA####_^AsAd..4^AsE^B5XW..T#^DyM2.^D3A^Dyd.W^DyCd^DyGW^Dyay.T^C7A^DGH^DyG^DcC..a^DyE2...d^DyO.3^Dyg.S.T#..a^DGO^Hkg.3.#.ag.##W##.Id^HkEh^HkXW.T..y^DyVY^DyGW..T.##.d^HxA^HkK2...da^IFAh..^HkXW^FrP#I^FrZ3....d^JdA^KKC^JaA^B5i^HlB^KqKY^HkG#^LWBW..~T^LLLa..3.d^MYC4^OcA^Dyb^Hk5^HkDG^HkrS^HmA^OcK^E_E..I^L3CW.^EeDa^FrF^PIE^FrlS.^FtA^Fr44^FrEh^FrCG^Hka^PKA^Hk4X^B5v#..0^OGAT^WsDd.^VvA#a^WsBA##A.^WsLg^WWB^SDB##a_^W0BhA.#^LWZT.^X5Ab^WBBA#####B^ZLBa..0^LWDG.h~T.h^WhJA..aA^LWA^TmF^XPA^WsXh^T8Ar##A^U-BS##d^UoDA..^ETAh.^YkA^bKAA..#^apBg.._..##^JyA#R.##a^OHB^aeUrWd0.WT^DGD##~##W..W...aa^RJE^W3CT..G^dYE_##..AR..A^ctB^bVDh..A..d^cXUyW...WT^FgA^B5EaW..d.A^B5IAg..T^NEF^B5A0.Yhh^emC^dOD^DzA^eQVb...#C..##WC.T.^BCA^dfA^eQBd^aWA##^WIA^S6A^IDC##.^GNBC##^JmBh^exDG^JdYh.^B5AS^HYA^WsN#.ha^f-B_^UzF~^c4Dd..^LhB...C.##aA..C^YlXyd^KXA^bVA^ebBC^JKB^KqNT.C^kfC.#.h##.##G.._^LWBC.a#Y^ijD^JdWyW..gWT^IYF~##W.CWdC.Ad^JdP^HkJC.Y^LOA^JdKh..a^RBYG...##y^RBGa.#d.A^oDBY^ntDC^AbA^oZAC^nfA...#^GtA.##._^o3Ad^bUB^LWVS..#..h##W.DT....a^MtG#...d^JdE...TDC^qnDY^kcK#D..g^o6B^gJZyaT^ovBW^P1AD^SZA^eQJG.##.C.D^eQO^JfB^p8B^NaB^J0AD^PIV^UzDWD^rhA^gJV...~T.D^rUIa.a^DnD^B5Dh....D.C^rfX^shBr^LWE^tmD^LeC.aD##.C^UzG.ad^UzC.^UzBD..G^UzBh..D^UzYWS^aICr^aeFh..#.D^p8BgR^M2A...D#^v9B^x2G^bKD.##.~^JdBCD^aeb^cBC^LWH..#.^HZA##E^LWDa^ctG#E^PQCd#.D^LWDd^0NAE..#.h^UzXT^ovBW..aE.h^yXB^cXC^HkK^S6LEd^rpA.##gD.^VfDE^cXa^JdFd.^AvA^pmOa^UzC^eQN....E.h##G^MXA.E^eQfa^BuC^UzAh.d##S##E^O9GE^UzG.^0mAD^eQE...~^3LBh..#I^W3D^Uza^eQPd^uwA^eQIE.T.^iCE^eQAEEY..a.D^eQI^MMAG^gJV..#.dE^l0KF.#...F^70AR^JzHF^9MK.d#h.g^1-B^UzB...a^l0caF.F##W^IlB^cXP^RBFG^HkNF^exD.^DGA^t5B^j7WSTg^UzBF^9tGR^-ZDF..#..d^l0B^eQLd^hsB.##F^LVAh^JdfrW..a^cXM.^TSA^l0Ja.d^cXMhFRF^j7AF^mgGdG..E^eQXF..^B5Ohdah^JdKF.FT..d^ntJ^7JB##^bYE#.g^NmA^JdZ^NPCT#F^-hAd^FfA^-nB^JdBG.H^u7FH^_FBhh..^emEH_^wFB^eQbWST.H.H.##y^9sB^6nIFH^BZA^fdAa^l0R^-OD^_FE^DzA^aebH^l0BHH^6GBG^dZF^_8B...a.T^7TDd.#.F##d^RBH...#I^l0ha^HkNH.W...g^RBJd.h.T^XNC^-bCH..Ya^yMA^RBHFH^21e^HkDH^aeG^KqB^-ZD^HkBH^2XA^_FCG.a#^t5B##d^RBDd.#..h^vRVJ^OnCWS.T..a.a^vRJ...g.J^-6Bd.T.H^vRK^vGE#J....^oDB^RBZ^94DW.GT^HvB^ntI...h^BNAJ..J^-ZF#R^oOC^p8Ba^tQC#..Jd^cXc^yiAWh.d.J^-ZL^qpBJ^l0E^ntN^qHGgH^AsCh^xKX^21A^P8F^4uEhJ^vReJ.YdJG^4uKH.dh.a^l0Xh^RBG^_YB^RBA^_8CI^JzH^vRD^zLBgd.#^4uD.~.##J##.J.J^l0b^s3Bb^6EA^2UC^4xBK^FKEJa...hTK^4uL.....K##.^CCA^apE^B5c..##r.hTd^O9A^4LD##a..Kh..J^ytBK^6nB^bAE^xKI^5xA##.K^8iA^6nXG^xKB.d.K^6nOJK^vRAh.K^6nNh...a^w_H^5lE^HkWrW..d^JdLS.W^lAA^4uGK^6nAK^4uJa.R.K..^rXA^4uG.Jg^RBVWK^tYPK.^tHA#.##K^4uCa^FMB^S6E^4uD...##G##J^tYC^4uc...#L^RBA^PTAL^HhE^fSAd^ijB^4uB^rfC^3XB^JbB..##L.^ppAh^j7eW.Ta^6cA^1GAL^l0Mh^21FG_T.L^cXN^FrA^TmG..KL.d^xKVS^6nD^V1E^xKFd.h.L^4uDg^eQOad^9XBL^8rEhLK^eQb^d6Cb##^8sA^0_D^f-A^BCA^-ZAL.T.L^4jD#^ebC^4uBd^vRAB.##h.L^vRZWd.#K..h^4uE^i5E^BjCR^jPF^94AL##.#^JHI^4uIL..h#g^08YhM#^21CTL^HvA^S6F^jPH.dh.TM^21B^JdC^9CB.##.G^aeDM^tZB^l0Y.MM.##r^kyE^tYGha.M#^jwA^4uP^Q1C.##L.hh.g^RMH^l0b^21D^HkEM^brF.hL##..h..T.M^21A^9DA^21EM^l0Ed##a.h.G.#a^8gV^l0PhhWd^vRLM..d.TM.g^tYKB^OGB^21FM^80A^B5V^l0J^_8Bdha#d.hG^JHA^l0DM^cBG^3hDM^dDG_.##^D9B#^B5XyS.#h.dg^4uBa##N^KqL^UzC...#Mh^B5G^AsF^4uAh^LWBd..N^4uZdTa^wIA^JdR.h^BDA##N..N.~T^RiB^4uH^x2B..G^vRCh....M^ntX^S6J^4uJa...N#^DnA...M_T^NwC^4uBN^7dBg#^eNB..h##N^xhB^-ZVh....G^-ZA^S6HN^8VAad...N^qzD^4uA^xKC^-yD_^9BAh...#R.##.N^GZA^LWWS.M^6nLNNW^p8B^6nGhh..Ta^4uJhg.B..dN^xKK^8gaW^2UDb.hT^HSA^vRKM^lIG^-ZA^vRHGa^j7D^rtA^DyANd^B5gr.h^apC^l0G^GuB^21C^l0Ng^HRA##.h#.Nd^RiA^xKb^cXF^InB^foA^ykC.hN^6nFZ^6nS.M^ijAda^IxA^Frd^7TDr##^gVA^PLAd^l0A^70GaM.hT.^HOB^OpA^UzE.##dg..h^JdB^6nbbN.#^hAA^vRCa##P...#hP^vRCB^RBF..h^8gAd^mgD^5wDP##._h^9fB^l0abS^UzO.hP^xKEh^B5Bh.g.#.P.N^xKHdd..^oIA#P##a^6nD^B5b.T.P^8gAa.hh..P^j7I..NP.#^0bA^21U^oOG^uEBa..d^l0WW^uOA^cXFP##S^RBFg^nMFP..T^8KA^cXM.##a..Pd.#I^_bBh^j7X^4uB^cXJP.W.d..P^4uJh^sCA^cXJNY^PIC^5aGdh.GP^vRVy..#.d.h^4uHSdU.#.g^4YC^vRBU^4uQ.h.#.P..##U^l0E.^SYB^4uWh#.UU^B5I.hU^6nH^LWGdP^6nJ^7TAa^pxB^B5C.G^B5aS.a^4uAyd^xKA^94E~#^PQC^HZA^-aA^J-B^xNCU^6oAU.##.U#^ISA^oDE^8gYda^RBD^-OEP^bgA^7_BU^I8A.U^aeE..#G^aeIh..hdU^RBhW^9DAh##b^ntES^LDB.##..U^-bA^ALAg^B5H^v9Ch.~a^F2B^vRB...U..#^4uVb^l0I^wbDh^ulFB^6DAd...#a..U^l0BV^RXB^tPA^AOB^HkD.V^4ub^57B^LWG^2pB^l0Ja^B5A.#^B0A^7TBV.U#h.hg^xKB^6nBV^LWcT^-DBb^IlB^S6K...#.Va^8gAd^21L^lmA^7ICh^j7B..V..dV^xKa.d^B5Chd^B5JVhU^E1A^xKT^8JA^9BA^AMB##gV^zbA^ntVW.dGWTU^vRJaW.a.VV^S6J...T^CaC^vRFR^7eBV^j7H^B5a^aePO^4CHRO^cXH^HkJ.ha^4uEO_^5EDa#gd^UzVWO.#h.a.##y^6nBG^B5Cd.^dcAa^vRG..V^xKKO^fSC^S6G^Uzb^j7Ag.##W.aO..^HkKOh^8AB^-sAa_T.O^4uHh^O-A^JdG.^JdB^j7ZO^tYB^S6J^cMCa..a.OO^weC^S6FV#d^giC^S6D^tYD^S6cS^o9A^6nHO^5zD#hhhOO^7_A^vRB^BuB^QiA^l0H...g.^eQE.a^l0XWO^6nN.d^84A^eQLaTh.G^6nJhB..a.O##^vqF..O...^PIX^9hAO##rS^1HD^aeG^jaKT.h^3UF^hsBg..V##h.#O.d^45Ad....aO^B5ad.##ba^B5E^vOB^yMFa##O.h.O.^4uA^xKH.GO^xKE^SDA^JcB^ntZ^6nAWS^3sD^ntHg..#^NaA^S6Q.^LCB##O^6xBO##.hO...a^pmX^8VCW^vRE^7hD##V...hO^DGA^zCB^ntIO##hG^4uC^cXFd..O^eQZ^_8B^RBC.##S^ulE^aeG.a.#^DRAh^tYF..a#h^MNCV^tYCg.O#.h^Jdch##y..T.^GtA^21F..O.d^iNEV^21E^j7BO^FfA^4uEa^9XAG..^B5Xy^21EO^adA^8rAY^cXI..##ah^aeA^YMD^21DO^ijC...h.g.##.O^4wA^eQZ^4uA^bVE#^-RE^65AQ^xKUa^6SC^S6ChdG^TFC^-ZJ"
TOWERS.mirror.title_blob = "潮眼门厅|双相回廊|镜门后庭|倒影阶|潮印市集|涟漪桥|双镜廊|暗潮回廊|潮印深井|回镜塔阶|潮心前厅|镜潮之眼|潮痕回廊|退潮阶|镜桥工坊|涟纹井|倒影库|双潮室|浅滩集市|早潮守卫|镜海长堤|明潮门|暗潮门|潮心石室|银镜渡口|水月厅|回声桥|潮印仓|断桥井|镜海守卫|浮光廊|折影阶|涟光库|双面镜|潮汐祭台|银潮守卫|深潮入口|沉镜廊|暗流井|镜灵祭场|深渊桥|倒悬厅|潮声库|无光阶|镜海回廊|暗潮王座|潮汐圣所|深渊守卫|万镜前庭|千面廊|折光大道|银潮城门|镜塔集市|双生桥|潮印高台|镜影工坊|回流井|镜城长街|万镜之门|镜城守卫|天阶入口|云镜廊|潮印云台|高天镜桥|风暴浅滩|镜云库|天镜回廊|潮汐星台|天门镜海|天门守卫|王庭外潮|潮镜门厅|深渊镜卫|王庭长廊|涟漪王宫|双潮内庭|潮印宝库|暗镜阶|折光王座|镜海王卫|深潮祭场|巨像回廊|镜海圣桥|王庭守卫|潮汐前庭|镜海之门|祭司长廊|潮心圣井|深渊回廊|镜海祭司|巨像卫城|双潮王座|万潮镜廊|归潮台|镜海王庭|无光镜海|潮汐圣阶|终潮回廊|主宰前厅|潮汐王座"
TOWERS.mirror.hint_first = "先拾潮印，再踩潮眼升到高潮；高潮时镜桥才能通行。|潮眼会切换低潮与高潮：浅滩走低潮，镜桥走高潮。|潮印可开启镜门并消耗；先数清本层需要的镜门数量。|同一座潮眼可反复切换，过桥后要记得回来改潮位。|行商只在无门区域，先整备属性再开启镜门。|黄门与潮眼串成同一条路：拿钥匙、升高潮、过桥，再转低潮。|镜门之后仍有高潮桥；潮印不足时不要连续开两扇镜门。|先用潮眼升到高潮穿过镜桥，再在桥后潮眼切回低潮走浅滩。|深井里有行商和两枚潮印，记得保留离开楼层所需的潮印。|高桥、镜门、低潮浅滩依次出现；每一步都先确认当前潮位。|最后一间行商可以补足攻防；从高潮镜桥去桥后潮眼切回低潮。|镜潮守卫守着上行通路；击败它后才能继续向更高层。"

TOWERS.gear.floor_count = 70
TOWERS.gear.map_blob = "######^AGA@.....h..##a.d...##.##.c^AIB##...1..^AZA.^AQA.##.p.....1.^BMBk###^AcA^AsDg..2..>^BtG^B5G<....2^BTD.1##1##.ca^B5Ch...d^B5S.^B5QG^CEE^B5X#.3d^DiC^DyDp^DcC.a.k^DyD.#.2^EWC^ETE.#...h^EkB2^AWGg^DyY^BYE.##^ALKc..p^GMA^FKF2.G^FVD###a^GlC2^FrD3....k^FrVS^B5Hg^HkC3^HkF^CaF##4..a^FrVh..d^IQA3^Frc^I8BG..4^JdD^B5T^JdDa^HkNd..h^KJC^B5k^FrVg^J-E.5.4##^B3A^GBA^LPC##.^LYC##...d4^FrX.c^MbA^MNI^M8C##..d..5^AWM.G.6^AsHh##..^EID5.^Hka^B5S7^PTBd.^H8A.##a^PLB6##..6..S^CPN^EID^B5c^MNA^NPP7^RBAa^NPCh^AsGG#7^NPH^ORFd^NlD8^NPZ8..##.9^NPD8^NPK^GMKg^RXF^LPC^HkAa^G4G^DyZ..a^PIaG^IFK^IQH#.0^JoB...z.d^Frgc.p..0^QgI^HOC.##^ObC^HOOg^KJJd...0^XYBah^Hke0^UHG0^UzHh...ka..a##d.d^IQCh^VfEG^ImQ^VJB^Jdaa.##S##.#A^WsM..k^PIBd..#0...#^AnA^WsG^GtA^XuBh##h^ClB^Wssh.##.^D9A^PpNa^azB^RBEA^RBCA..G##hd....ka^RBfA^BNG^RJFA^eQB^QjA^emCh^HkF0a^NED^LWo^DGBa^XgA##h^gJH^fdEd##.Ah.##.p^COA^gJK0^X5F^eQaA^aWC^aoA^iCN^gLA^iCEh##Ap^gfD^iCKah.^TjA....0^iCYC..^UdC##.C^jgAh^RBQa^AsD^QrC###GA^YlMCh^Wsea.##b^WWA^SDA^WAH^j7Bh##C.^USE^ZRFC^kGDB^nRB..A.a^aebA.d.##r.^D-B##^K4A^BVF^jaD.^mNB^d4A^YdH#####R^B5D..Gd^cXgS^BjAa^ppB^D6E....dC^ctIg^qcA^qKC^ocB^JyB^bVD^aeZ^g1D^JdLa^cXC^rfEC.C.##a^JdUA^YwA^mVB^pmYD^cXPd^niD^pmH.C^r7C^uEAg..d^dZG^sZBhD^S6jh..C.##^sWD^pmFd^GBA^fpC^u7HD^vKAD.##.^EgC##^mSA^Hkh.a.D^j7Ig^hWI^LsP.##^B2B^OGA..d^PICC^iCZ^BuC^RBUd^rUA^HkA^zDBh^PtB^zDJd^KfB..DG^xKb^KfE#d^xKF^gfDk^txB.h^jlTC^mVC^1zCD..#.D^tYbG^xKPD^j7JE^jaE^PHBa##h^2uAE^HkEE^EpD^rfgbS^kGE^rfGED.aE^Y-C^S6F^u7B^IIAd^S6L^rfl^SNB^6qBG^rRBd^wzA^tYLD^uEMdE..E^L3G^vRjg^vRF^KqF..E^XCG^u7Cd^dGC.E^VJC^oOJ^21WEd.#^OGC#G^SvB^j7IEk^UdB^l0E^6nM^VqC^_QD^KJA^4ueg^5sB^_8AF^tYJE^rfPF^6nAd^JoA^l8A^okD.h^tYzh^8gBG..F^SOC^3AF^ixC^LWEF^a1A^JwC^21cF.^4CC.hd^SyB^PTB.F^3LOE^3hI^c1C^oOG^21n^UHF^8rCa^72B##G##F^2fH^eeE^_FFE...##F...h^6nXF^qoD^l0CE^l0N^yXC^ECA##^7bA..a^-ZI^GNC##g.h.h^-Zkh.##^JWA^21J^1dCda.H^9MGG^-ZAhH^-ZC^tuD..H^21c^hLB^LWEF^_iAH^NaA^-6NH^3sF#^1hB##g^ntG^Jdg.^ntAd^jPG^UlD...H.H^-DMG.ad^-vCF^UzrS^m2E...a^aeD^j7C..F.h^FgD^-IB^HkBg^tYM^FrF...H^8gW^WLE..H^nqC^xKP^LTA^xQAph^wsA^vRKH^G4G^eQdh^dOJ^6nAJ^HOB^l0Ig^6RJa^6nLJ^VfBd^6nXc.p^00A^vRA.^HOCd^KyA^tVAJ^-ZMJ^3hF^qoB^cXM^4uZh..g##r^W3E.##J^w0D^BiA^tCJ^1RAH^IIC^7XA^vRJ^4uZH.d^2UCh.J^21Na...J^p8B^cRA^RBE^21L^WsF^tYc^vREJ^B5O^-DA^pxA##.d^6nA^iuD^6nH^PgA^MjC.h^8gXG^57B^vRK..K^vRFK^lpA#J^d6E^YaDa#K^emQdd^08e^21A^1HA^leB.##hJ.K^85Fa^aIL^giBd^21KgaK^aelJ^S6L^vQC^clC^NEE^21BG##d.K^cXRK^Ylg^91A^RBQh##K.^8aAJ##.ph^4uC^21JK^uPB^m_A^FrW.^FLA##h^rcB^l0A^cXJJK##G^UzHh^rUE^4uH^t5Gd^-ZVL^3sDS^S6LhL^4uBK^45D#^jwDa^ntI^oDLhg#..^RBZ^aeCKd^-ZF^hsI^-nC^AeEL^5lC##.L^7TA^vRGG^4uga.##b.d..hg^JdO^leSL^3ZFL^xKHh.Ka..k^NPZL^S6B.K^DyT^6nLh...^H1A##.h^vnD^EKA^7IC^WsW^eQEh^iDC^6nLL^-OD^KvA^l0DL^JdQd^-ZAaK^6nWa..M^nMA^U6D##.hd^uWA^4uHL....M...##M^DwA^tYF^l0B^zDJ^JdcM^S6BL^JHD^ssBg.a.a^ELE^GBS^gUC^aeCM^rfA^UzZh.M^HOQ^NPB^ulC^HOB^cXE^tYJh...d^H6BM^l0b.g..M^3hE^j7Ka....h^zkC^l0Cdp.d^A3B^l0H^-wAh^GXB^tYk^yMD^vRB^BCF^4uA^ntCMp^82D^vRQ..MG..h^UzXN^DGC^l0L^7pCk^_xAa...^LWC^cXBM##..N.^cyA^69D^iVB#^eQZ^_xC^04C^xKO^WAFNN^LWB^1SBd###G^ZfC^-ZD^X5A^4uaN^08Ed..N^UdK^4uG^L0E.M^VfO^2JC^6vAkg^8gWM^j7D^cXW^6kC^--B^21A^niB^vRE^ttAN##..had..N^xKVN^ZcOc.p#M^iFAaa^tYH^1hAN^uEEdg^HOA^YwB^a0J^-ZV^zDD^HkXGw^pxC^6yC^gKA^S6Wa^-ZK"
TOWERS.gear.title_blob = "机括门厅|齿轮回廊|推箱工坊|滑轮厅|轴承集市|联动闸室|杠杆回廊|双轨井|齿轮守卫|机心回廊|机枢前厅|机枢王座|黄铜齿轮廊|棘轮井|滑块工坊|压簧厅|联动库|齿条回廊|轴承集市|棘轮守卫|重锤长廊|偏心轮室|导轨工坊|双箱闸室|齿链桥|滑轮塔|传动井|锁齿厅|逆止阀室|重锤守卫|铜臂回廊|飞轮井|铆钉工坊|双轨栈桥|齿轮集市|扭簧厅|连动闸室|冲压回廊|传动核心|铜臂守卫|旧厂入口|废齿轮廊|断轨阶|铆接大厅|蒸汽井|飞锤库|机括回廊|旧厂守卫|黑铁大道|双轮长街|齿轮市集|铸铁桥|传动高台|发条塔|轴承回廊|逆向工坊|联动核心|黑铁守卫|机心阶梯|发条守卫|千齿长廊|重锤回廊|铜臂工坊|飞轮大厅|齿轮王庭|机括圣所|联锁王座|机王前厅|千齿王门|千齿王座"
TOWERS.gear.hint_first = "撞箱子可推一格；推上压板能打开联动闸。|联动闸关闭；先找机关箱与压力板。|机关箱只能推到空地或压力板上。|压力板可走；机关箱压住才会开闸。|先在行商处补攻防，再继续推箱。|推箱也算一步；推错可撤销。|箱子离板后闸会关闭，别被困住。|箱子后方或落点被挡时推不动。|先拿成长宝石和药水，再碰守卫。|先清可走区域，再处理箱子和压板。|先补属性，把箱子推上压板再进闸。|击败机枢领主并开闸才能通关。"

TOWERS.sundial.floor_count = 80
TOWERS.sundial.map_blob = "######^AGA@.f.f....##f....^ALA^AKC^ALAd....d##1..1^AhBh^AsB2##...g^A3Fa^BCEh.ea>^BtG^B5G<^BuA1.##f##f..2..##.G.f^BCB^BjA##.##^B4C.^C6Ae^DBA^CZAad^CwL...h.^B5V^DyJd..##r##.a.##2##.^DdC^B8B^AID..da^EeCg^CPDR^FPB3.h...e2^B5a2.##f^FsC##b^BjFh^FtB^B5E3##a..G^FVF^EIEB^HIB.d..2he^DyVfS^GiC^FrA..a##...f.3^HvF^DnDh^ETA^FrH.....3^IbAa^ImEh.d4^B5W..h.3^B5G.##.3^JyA^IxD##4^DcK^B5Jd.##.hd.G^KfDa...^Hkcd##ffb^LWCf^HOJ^EIB##.5^JoAa^LMA4d##.4^IHAh^FrI.....^FrW^NPAG^HkI^NaT..6^NwF^JdD..h^OGAad..5h.##..5...ed^HkVf^N7Cf##f.h...##S..fd^BjAd^PbB7^FrX^CPIg^NPeff^CwC^HkFf8.f..h.d^JdL^PINda..G...##a7^SEA^ClF^PIff^Q1A^HkBdh##.##y8^PIT..dh##9a^PKB#####Y^HkE8^Hke^B5B^UeA^JdEa##r^UGAh^RBJG.dv^VfI^JdA^RBC.0^Jdb^JSE##ag^UdAffa^HcCf0^H3A.##0^HwA^WsG^UoO.^PeFe^WsZG^FgE^BuBa^WhCf^BvC^WaB^ZiAa^VJK^RtO^PIYS^MNDy^TpA^HvAA^FdCfA^SNA.##0^AKB.##^J2F^abA^Y7D^HlB^Jdcy^OGDf##^NaDf0.G^B5C^DyDAd^cOB##^VXA^WsN^B5J^Fra^WsC0h^ebBA^FMB^B5C^SvA^HkE^DnF^NwQ^Dyr^ORAfA0^V9A^DyH^MvF^Hk5^HkEh^WhB0^cBAffA.a^HkDd^dvE^aTJ^JdMG^Jdj^jwEr##.a^B5CC^LWDCC^iFC^GAC^JdIG^a0I^gKB^B5hd^aTCAd^PIBC^h6A^NEHC^B5Ea^LMC^NlH^Hkn^RBH^BbA##ffC^U-F^DUA^LWH^RLC^O9P^RBld..##S##.^LDB^DyA^FrB^PID^RBQ^aLD^RBpr^FrH^LWC^HkEC^NaE^nNF^PSC^S61...#^h3E#^WsCD^AWD..h^AhBDad.e^uEACag^A3Cd^A3Eh...#^LZB^BYB^tYUb^WsHa^cMAffD^apC^o7FD^LgB^RMI^JdyS^jwE^JSFD^S6DDdg^vRC^FgG^PIK^S6s^vyAG^niBC^aWA^DyA^ciADa^WjA^RBS^Jdy^YlI^cXCfD^y4CDC^O0B^UzI^1oE^kfG^B5r^rUD^PICED^aeDE^eQDE^S6P^aeX^eQag^eQC^cXDE^gJDEd^iND^UzED^xjE^iNF^cXs^iCCE^FrD^cXDE^2qED^gJF^j7W^Uzt^lqA##ffD^WOA^B5C^FrAh^Uzg^Wsj^RBOE^RBFd^RiBE^RBEDhG^R4Ca##.#g^RBF^_bD^RBYS..#^NEB^BCE^B5FF^S6EF^cXFd^BjE^TxE^SvC^S6f^z6E^-OA^JdD^l0CF^ntDF^rfE^xjF^JdJ^eQo^xKB^DTB##ffE^l0CF^-kE^l0F^iVA^cX5^gJC^DyHF^l0D^FhC^hhH^CYB..##G^tY0#a^iCD^JdMF^a_E^HkGh^bVDg^Hkx^tYIH^ntCH^xKDH^HkF^lgB^tYH^RB3g..##b^WsG^B5Q^vRd^dDB^ntqF^eQCH^ntNHa^DyE^eQ5^pmDg^l0BH^cXCf^gUDH^DpB^-OH^rUF^j71^-OG^HkE^8SBH^PIE^4uQ^LWyr^B5I^-kBJ^B5DfJ^eQD^08Fh^21T^vRj^B5I^4uDJ^4uDJ^4kB##H^eQe^xKI^4ufSfJa^2qCfH^eFCJ^94E^-OFh^S6F^6yP^08h^pmF^FrM^gJD^vRG^Jd5^tYUJ^cXNJahg^tYBHah^tYS^7pA^aehG^RBC^HkF^zDCKK^-kCK^kFB^S6X^RBjS^YlHJa^4uBK^4uG^57BfK^HbB^vRS^l_F^8ghJah^-ZAKK##h^RBBddhG^-OT^oiA^6n5^l0F^FgD^2qDfK^rfDJ^LMC^6nI^LW0^j7G^-ZBKK^21NJ^WsE^cXFh^j7x^S6ES^vRFfL^8gDf^tYDLK^DyD^cXU^RBo^zDDK^4uCL^aeNLa^eRB^4u5^tYQ^8gAL^NEDfLdg^l0C^S6F^vR5^4uCa^4uCad^3AAfL.h^8rBL^JeB^LhT^4uWg^tYY^BuB##.^IrA#ff^JdDL^vyEL^-PC##ag^Jd5^cXL^6nCM^4uCML^-kDM^tYE^Jdi^vRfb##.L^8gCf^eQDM^8gDM^UzP^l0X^tYf^8gA^08BM^gUC^l0FML^ntE^tYE^mVF^kRG^Wsl^DyHM^DyF^vRG^pFB^xVFg^l02^vRDLa^8rAfM^LWDMa^ntN^zCC^eQ5^LWF^UzBNM^6nF^7ICN^4uE^LW5^xKD^LWLNM^xKDN^SvE^h4C^ntH^xKX^6nfS##N^6nDNM^r1E^apD^pwB^8gB^6nH^4u2y##.M^08CN^rfD^FhC^0bH^tY5^YlM^RBFg^_uAN^EGA^vRU^rqL^ntrS^6nGf^ntFa^6yBsssd^ntBNdhh#g^45D^ntCG^Uz5#ffs^zDCsN^4jEd^eQO^xKy^eQIa^iCBfs^4uG^l7Bs^-ZEN^4u5^cXDh^4uBt^cXCt.d^6yCs^09A^cXtG^RBb^xKD^vRCts^l0Nt^RBF^l0E^vRF^l0n^_QEb##.a^IxAfft^RBDs^21Dt^2_B^vR5^vRGh^PICd^yBAffu^6nDut^3ACf^S6E^xKU^S6I^4uf^tYA^-kAu^8MB##fu^y4Dt^l0P^aeA^-OH^RBs^BlA^B5AG^-vE^_mBth^eQE^nt5^FrDg^-ZBu^UzCo^LWDoa^EIC^ntsG^6nso.#..g^6nIxuah^6nBah^6nOG^xKZ"
TOWERS.sundial.title_blob = "晷火门厅|余烬回廊|火种阶|裂境长桥|炽砂集市|沉烬井|晷影回廊|熔光台|余火炉心|烬风阶|晷轮前庭|晷火王座|余烬门廊|晷影长廊|熔砂集市|灼石井|火种库|日冕阶|烬风廊|暮色前厅|灰烬工坊|炽砂回廊|日晷中庭|裂光井|余火圣堂|熔金走廊|灼阳集市|焰纹石室|烬流长桥|晷针大厅|熔蜡回廊|火幕井|永昼阶|赤砂祭台|阳燧工坊|炽光廊|火云桥|灰烬回廊|日轮集市|灼影厅|熔炉长廊|晷盘密室|烬火高台|焰羽井|赤日石室|流火栈桥|熔芯工坊|晷光市集|灼焰回廊|余烬大厅|熔日井|火镜廊|日蚀长桥|烬星祭台|炽阳工坊|焰沙回廊|晷影高台|火脉井|熔辉集市|灼空长桥|日冕回廊|烬海石室|焰轮大厅|炽天井|晷火圣所|熔阳栈桥|余烬王廊|日曜祭台|火心回廊|灼世工坊|熔昼高台|阳炎井|晷轮王庭|炽穹回廊|永昼石室|熔日圣堂|火冠长桥|阳燧王廊|永昼前厅|永昼王座"
TOWERS.sundial.hint_first = "战斗或拾取火种蓄晷火，再突破结界。|结界会消耗晷火，不足时无法通过。|高层结界门槛更高，留足晷火再走。|击败怪物也会获得晷火；先清弱敌。|行商可补属性；晷火只用于破境。|结界破开后永久留路，可回头再走。|先拿火种再碰守卫，晷火不会丢失。|晷火不足时只能绕路或回头清怪。|结界每 3 层提高 1 点门槛。|高攻守卫损血高，补防御再挑战。|留够破境晷火，再向塔顶前进。|击败晷火守卫并突破结界，通往上层。"

TOWERS.oath.floor_count = 80
TOWERS.oath.map_blob = "######^AGA@b1a#....##1##d^ALB2#hgB^AWAa#h.^AhBd..^ALC....#.##^ALB^AOC^AhA^ALF.>^BtG^B5G<12d^A5A#1##h^ALBad^AKA.##a...i^CaAG^B0C^B5B^ALE.^CEH^AWE^B5W23ad..ja##y##d^DFA#2ahg^CPB####Y^EkA^CNB^BYG^AhB^AoB^B6D##dn^B5b^DeB##2##G.##..##3a^DyD^BYFd^D9E^B5Q^Dyn3^DyAG##S^FrB###4d^DxA^FrA^HHA##h^ALE^FjG^FrE^DyFg^Dybb3a#h...##3^JdE4#h.^JdD^JSDdG..#i^Jd5^JdDr5a#h.jh##4^LWB#^B5AR^LWCg^LWj#^LWEhn^LWa44ah^KvAb^JdB.##5a^LrA^JdBB^JdE^Hk5^DyG67^LWBS##g^LKB6a^F-A.##^JnC^PIB^HkS^MCDR^KJB^LWb67^LCA##y^PIE6d^OcD^D8C^PIB^LWC^B5T^N7B^PIcb8a#..jh##8##h^HkB9#dh^JdN^S6Eg^HkaG^Hkb0^HPB##l^ScA.^FgJ^FrE^SvJ^S65bA^WsCS^DyB.##A#d^WsE^NPE^PJC^Ws5^WsAAadG^BuC^V4D^HZFhh^SvH^Ws5^YlFyAd^WsBA##h^WsBa^UzI^WsB^TOB^Ws5^aeCCCd^LDBb^HkEAa^LWE^NPE^YlG^NPT^P0B^aecSA^QtA##C^bjEC^PIEd^S5B^WsJ^cBK^cXsCAa^dpBb^gJEC#d^WsNhh.i^gJ5^FrHah^aeAb^S6E^EGB^h3C^iNB^TOB^gJU^eQFh^Hkc^FrGh^eQB^FrA^eQO^TFF^eQ5rDaag^PICdh^gJADC^gJH^WAC^iCa^j7nDC^PICr^l0ED^YlF^jPF^Wse^YlB^B5eah^WsAD^oyB#^ntC^LWK^plC^LWT^l0FG^l0bDC^rfC^LWFD#hG^YlXh^rf5##<SD^PICD^rfEC^cME^eQF^ILA^rf5^tYDEDa^WsBy^frC##E^RBF^aeI^eQ5^B5Gad.^pmAE^iCED^UzEd^xJB^pmZ^uEA^pmmyD^zDCE^zDEE#dhY^S6MG^zD5^aeIEa^G9BS^rMA^B5B.^B5BD^eQP^Jd5^HkA^aeCE^08E^HkA^08D^l0Ei^085^21FFEdg^08AF^eQG^rfH^1DB^085^xKKF^4uCF^l0E^LWF^rfq^eQjFF^rfC^08C.##E^gdA^08Jg^08a^j7oE^l0CF^8gE^CNB^l_C^LhB.^Hk5^HkKad^tYA^YlC###F^4uFh.^1HC^rfb^eQnHF^8gCy^tYEH^l0F^pxF^zDe^xKjrHa^0yBS^UzEHFd^nty^cXjH^JdDH^tYG^hjB^UzH.^8fB^Jd5^FrCHa#g.ja^ntE###F^ntS^8gjd^8gbHFH^HkO^NPEh^LWD^F_B^085^tYDJH^vRE^-ZCJah^6yC^-ZF^INA^-Z5^JdG^_8BJ^eQEJa^trA^4uIh^l05^-ZI^DxAjG##Jah^tYC^xdC^w_L^S6Y^tYnJ^8gDJ^_mEH^8WC##^igA^vRg^8go^HkDS^HkG^HQB^2JH^H4B^tY5^-ZCK^6TB##K^xKEJ^PIE^xKJ^8rF^xK5yK^tYCK^tYEJd^S6E^LLE^Uzm^tYcKJa^2OBy^4uEK#h^j7Ca#G^tYN^4u5###<SKJ^B5O^l0Da#^8hB^-kA^vR5^DyI^HkE^RBCK^WtC^j7L^08B^kGF^4uyLKahh^8gCd^7oBL^l0I^LWC^S6a^tYnLL^eQCb^l0EK^l05^8gfL^JdC^tYFL#d^h3CK#^xLB^tYHg^215##<b^DeA.##L^08EL^tYEdh.^ciC^tY5^HkMd^tYAy##hg^HkD^aeG^2JB^tY5^-ZJMM^rfC^ntC.##^H4A^l0K^W2C^j75^8gC^FXB##M^4uB.##M^S6F^4uQ^8KK^8gsM^JdDy##h^_8BM^RBG^21EG^l1B^215^zDBL^WsC^DyC#^DyC^tYD^l_B^cXb^tYnM^JJB##y##ah^j7AMM^21H^JdC^ebE^j75###<SN^B5CN^l0E^JxB^4uU^l-C^l01NN^xKN^LqA^4uO^l0b^xKjNaa.^8gAN^08EM^NPE^ntF^DnF^l0b^8gcN^PID^B5C^0xI^pmF^p6B^4u5^08DN^tEA^l0HN^JdI^0QB^-kF^Hk5###<&&^rMCb^l0ENa^LCB^_mHdh^l05^B5Kg^tYA^8gFN^cXE^vRF^cXf^4uB^8gc&N^s6A##&^HkG^JdE^vRE^vcG^8gP^tYo^FrDS^hkC##&^cXENd^S6k^vRo!^8gC!^-ZE^B5F!dG^UzF^eQ5^-ZG!a^tYC!^eQE&^WsE^S6Q^l0b^tYc!!^HkCS^eQE&^eQP^vRW^Frv^lCA#!^vRE&#dh^jwBa^l0E^tNA^vR5^zDE!^niC+^xKE+^vRG^xKDhh.i^vR5^xKG!^tYC+^tYE+^aePd^tY5^-ZI+!^-GC^aeF^B5A^YlK^21m^8gc+^DeB^pmA^NEC^S6F^ntE^aeW^cXsb++^vRE^HkEaG^tNB!^vREad^l05^DyJ+#g^tYCd^uvA#!^4uG^B5E^4ua#^6nEdn^6nar!^08Cm^tYE+^XAA^6cC^zOB^-tB^xK0"
TOWERS.oath.title_blob = "双誓门厅|初誓祭坛|剑盾双门|回声圣堂|抉择回廊|双誓中庭|剑盾试炼|誓言长厅|双门圣所|终誓前庭|剑盾长廊|双誓王座|誓约门廊|立誓之阶|剑盾回廊|守誓前厅|双誓集市|誓纹圣堂|剑盾高台|誓言井|双刃长廊|古誓祭坛|坚盾石室|回誓大厅|双誓作坊|誓火中庭|剑誓回廊|盾誓长廊|双门拱桥|誓言圣所|双誓井|剑盾祭台|立誓长厅|缄默圣堂|双誓王廊|誓约回廊|剑盾栈桥|古誓大厅|双门集市|誓纹井|剑刃回廊|誓盾石室|双誓高台|立誓中庭|剑盾圣堂|誓言长桥|双誓熔坊|剑盾市集|古誓圣堂|双誓回廊|坚守石室|誓言拱门|剑誓高廊|盾誓圣所|双门回廊|誓纹长厅|立誓集市|双誓石室|剑盾中庭|誓言高台|古誓长廊|双重祭台|剑盾井|守誓回廊|双誓圣所|誓约之门|剑盾大厅|双誓前廊|永誓圣堂|剑盾盟约|回响石室|双誓高庭|圣誓回廊|剑盾长阶|誓言祭台|双誓议事厅|剑盾圣桥|誓纹王廊|永誓前庭|永誓王座"
TOWERS.oath.hint_first = "登双誓碑选剑誓或盾誓；誓门只认对应誓言。|剑誓加攻击，盾誓加防御；选择永久生效。|剑誓门需剑誓，盾誓门需盾誓；主路可绕开。|角落剑盾双门后各有奖励，按誓言开启。|先立誓再开对应誓门；双誓都立可开两门。|双誓碑可反复回访；暂不立誓会保留祭坛。|剑誓与盾誓都加 5 点，偏科前先看商店。|击败怪物拿金币，行商可补足偏科属性。|双誓门后的奖励可选拿；残血不要硬闯。|双誓守卫守在第 12 层，别忘补生命。|誓门只看誓言，不需要钥匙；先看誓言数量。|击败双誓守卫并踏入光门，继续向上登塔。"

local TOWER_HINT_POOL = "行商和补给都在起点侧，先整备再越过锁线。|本层守卫成组出现，进入右侧前把生命补足。|先把本层强化宝石收齐，再碰高攻守卫。|新巨像攻击明显提高；生命偏低时先去行商。|红门前有补给房，先拿药水再继续向上。|守卫群伤害密集，不要在残血时硬闯。|潮眼可以反复切换，过桥后别忘了回路。|镜门会消耗潮印；进门前先数清本层机关。|钥匙与潮印分开计算，别把潮印当成钥匙。|行商只在安全区出现，有金币时先平衡攻防。|浅滩在高潮会隐没，镜桥在低潮会断开。|潮印有余量时再开可选镜门，避免挡住主路。|箱子不能一次推两格；每次推动都算一步。|终点门前整理好生命与钥匙，再挑战机枢兽。|结界层会消耗晷火，先蓄够再靠近。|战斗与火种都能蓄晷火，别漏火种。|楼层越高，烬火结界门槛越高。|结界破开后留路，可回头再走。|晷火不足时先清弱敌再回头。|先拿成长宝石与药水，再碰守卫。|立誓后仍可撤销；试错不会损失进度。|誓门只看誓言次数，不需要钥匙。|角落剑盾双门后各藏奖励，按誓言开启。|双誓碑可暂缓；稍后回来仍能立誓。|剑誓偏攻、盾誓偏防，按当前短板选择。|本层有双誓碑；先立誓再开对应誓门。|点格子可查看物品、机关状态与怪物详情。|钥匙与机关门互不替代，分别准备。|行商可反复回访，金币别一直闲置。|残血时先回行商层补生命再前进。|高攻守卫损血快，补防御再挑战。|先收成长宝石与药水，再碰高阶守卫。"
local TOWER_HINT_POOL_COUNT = 32

local LZ_ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
local LZ_VALUE = {}
for index = 1, 64 do
    LZ_VALUE[LZ_ALPHABET:sub(index, index)] = index - 1
end

local function lz_decode(blob)
    local ring = {}
    local total = 0
    local chunks = {}
    local chunk = {}
    local chunk_size = 0
    local function push(byte)
        total = total + 1
        ring[((total - 1) % 4096) + 1] = byte
        chunk_size = chunk_size + 1
        chunk[chunk_size] = byte
        if chunk_size == 64 then
            chunks[#chunks + 1] = string.char(table.unpack(chunk, 1, 64))
            chunk_size = 0
        end
    end
    local blob_size = #blob
    local index = 1
    while index <= blob_size do
        local character = blob:sub(index, index)
        if character == "^" then
            local offset = (LZ_VALUE[blob:sub(index + 1, index + 1)] or 0) * 64
                + (LZ_VALUE[blob:sub(index + 2, index + 2)] or 0)
            local length = (LZ_VALUE[blob:sub(index + 3, index + 3)] or 0) + 6
            for _ = 1, length do
                local source_index = total - offset + 1
                if source_index < 1 then
                    source_index = 1
                end
                push(ring[((source_index - 1) % 4096) + 1] or 32)
            end
            index = index + 4
        else
            push(string.byte(character))
            index = index + 1
        end
    end
    if chunk_size > 0 then
        chunks[#chunks + 1] = string.char(table.unpack(chunk, 1, chunk_size))
    end
    return table.concat(chunks)
end

local function nth_field(blob, index)
    if type(blob) ~= "string" or index < 1 then
        return nil
    end
    local position = 1
    local size = #blob
    for field = 1, index do
        if position > size then
            return nil
        end
        local separator = string.find(blob, "|", position, true)
        if field == index then
            return separator and blob:sub(position, separator - 1)
                or blob:sub(position)
        end
        if not separator then
            return nil
        end
        position = separator + 1
    end
    return nil
end

local function economy_for_floor(floor)
    local number = math.max(1, math.floor(tonumber(floor) or 1))
    for index = 1, #ECONOMY do
        if number <= ECONOMY[index].max_floor then
            return ECONOMY[index]
        end
    end
    return ECONOMY[#ECONOMY]
end

local function shop_cost(economy, kind)
    if kind == "atk" then
        return economy.atk_cost
    elseif kind == "def" then
        return economy.def_cost
    end
    return economy.hp_cost
end

local function sundial_breaker_cost(floor)
    return 2 + math.floor((math.max(1, floor) - 1) / 3)
end

local HELP_ITEMS = {
    {
        title = "移动与查看",
        body = "方向键或滑动走一格；点任意格子可先查看名称与效果。",
    },
    {
        title = "战斗",
        body = "撞向怪物即开战，勇者先手。预计损血会显示在信息栏。",
    },
    {
        title = "钥匙与门",
        body = "钥匙开同字门后消耗。门后的补给与通路需要自己衡量。",
    },
    {
        title = "成长与行商",
        body = "宝石永久增加属性，药水恢复生命，金币可在行商处消费。",
    },
    {
        title = "换层与撤销",
        body = "踩楼梯自动换层并保存；可撤销最近 10 步，误开一扇门也能补救。",
    },
    {
        title = "特殊机关",
        body = "镜潮塔：潮眼切高低潮，浅滩/镜桥/潮印门配合。机枢堡：推箱上压板开闸。晷火塔：战斗或拾火种蓄晷火，达门槛过结界。双誓殿：登双誓碑选剑誓或盾誓，开对应誓门。",
    },
}

local G = gfx.G

local ui = {}
local save_data = nil
local screen = "home"
local overlay = nil
local current_tower_id = "copper"
local current_cells = {}
local current_pos = 1
local selected_index = 1
local message_text = "选择一座古塔开始试炼"
local home_message = "五塔开放：铜锁70、镜潮100、机枢70、晷火80、双誓80层现已完整开放"
local undo_stack = {}
local press_id = nil
local touch_start = nil
local last_raw_gesture_ms = -10000
local last_fallback_gesture_ms = -10000
local action_counter = 0
local shop_message = ""
local oath_tile_index = nil
local screen_before_help = "home"

local function clamp(value, low, high)
    if value < low then
        return low
    end
    if value > high then
        return high
    end
    return value
end

local function safe_int(value, default, low, high)
    local number = tonumber(value)
    if not number or number ~= number then
        return default
    end
    number = math.floor(number)
    if number < low or number > high then
        return default
    end
    return number
end

local function current_ms()
    if sys.millis then
        local ok, value = pcall(sys.millis)
        if ok and type(value) == "number" then
            return value
        end
    end
    return 0
end

local function text_width(content, size, bold)
    if gfx.text_w then
        local ok, width = pcall(gfx.text_w, content, size, bold)
        if ok and type(width) == "number" then
            return width
        end
    end
    return #tostring(content) * math.floor(size * 0.62)
end

local function position_of(index)
    local zero = index - 1
    return math.floor(zero / GRID_WIDTH) + 1, zero % GRID_WIDTH + 1
end

local function index_of(row, column)
    return (row - 1) * GRID_WIDTH + column
end

local function direction_delta(direction)
    if direction == "up" then
        return -1, 0
    elseif direction == "down" then
        return 1, 0
    elseif direction == "left" then
        return 0, -1
    elseif direction == "right" then
        return 0, 1
    end
    return 0, 0
end

local function new_hero()
    return {
        hp = 1200,
        atk = 10,
        def = 10,
        gold = 0,
        keys = {y = 0, b = 0, r = 0},
        seals = 0,
        ember = 0,
        sword_oaths = 0,
        shield_oaths = 0,
    }
end

local function new_tower_state()
    return {
        floor = 1,
        completed = false,
        hero = new_hero(),
        steps = 0,
        floors = {},
        tides = {},
    }
end

local function new_save_data()
    return {
        version = SAVE_VERSION,
        active_tower = "copper",
        towers = {
            copper = new_tower_state(),
            mirror = new_tower_state(),
            gear = new_tower_state(),
            sundial = new_tower_state(),
            oath = new_tower_state(),
        },
    }
end

local function active_state()
    local tower = save_data.towers[current_tower_id]
    if not tower then
        tower = new_tower_state()
        save_data.towers[current_tower_id] = tower
    end
    return tower
end

local function tower_info_for(tower_id)
    return TOWERS[tower_id or current_tower_id] or TOWERS.copper
end

local function current_tower_info()
    return tower_info_for(current_tower_id)
end

local function tower_floor_count(tower_id)
    return tower_info_for(tower_id).floor_count
end

local function tower_floor_title(tower_id, floor)
    local info = tower_info_for(tower_id)
    if info.title_blob then
        return nth_field(info.title_blob, floor) or ""
    end
    return info.floor_titles and info.floor_titles[floor] or ""
end

local function tower_floor_hint(tower_id, floor)
    local info = tower_info_for(tower_id)
    if info.hint_first then
        if floor <= 12 then
            return nth_field(info.hint_first, floor) or "向塔顶前进"
        end
        local index = (floor - 13) % TOWER_HINT_POOL_COUNT + 1
        return nth_field(TOWER_HINT_POOL, index) or "向塔顶前进"
    end
    return info.floor_hints and info.floor_hints[floor]
        or "向塔顶前进"
end

local function tower_map_definition(tower_id, floor)
    local info = tower_info_for(tower_id)
    if info.map_blob then
        local maps = lz_decode(info.map_blob)
        local first = (floor - 1) * CELL_COUNT + 1
        return maps:sub(first, first + CELL_COUNT - 1)
    end
    return info.levels and info.levels[floor]
end

local function tower_state_for(tower_id)
    return save_data.towers[tower_id] or new_tower_state()
end

local function valid_tile_symbol(symbol)
    return symbol == "#"
        or symbol == "."
        or symbol == "<"
        or symbol == ">"
        or symbol == "Y"
        or symbol == "B"
        or symbol == "R"
        or symbol == "y"
        or symbol == "b"
        or symbol == "r"
        or symbol == "a"
        or symbol == "d"
        or symbol == "h"
        or symbol == "g"
        or symbol == "G"
        or symbol == "S"
        or symbol == "W"
        or symbol == "I"
        or symbol == "T"
        or symbol == "~"
        or symbol == "_"
        or symbol == "c"
        or symbol == "q"
        or symbol == "p"
        or symbol == "k"
        or symbol == "f"
        or symbol == "e"
        or symbol == "i"
        or symbol == "j"
        or symbol == "n"
        or ENEMIES[symbol] ~= nil
end

local function valid_cells_string(value)
    if type(value) ~= "string" or #value ~= CELL_COUNT then
        return false
    end
    for index = 1, CELL_COUNT do
        if not valid_tile_symbol(value:sub(index, index)) then
            return false
        end
    end
    return true
end

local function sanitize_hero(saved)
    local hero = new_hero()
    if type(saved) ~= "table" then
        return hero
    end
    hero.hp = safe_int(saved.hp, 1200, 1, 9999999)
    hero.atk = safe_int(saved.atk, 10, 0, 99999)
    hero.def = safe_int(saved.def, 10, 0, 99999)
    hero.gold = safe_int(saved.gold, 0, 0, 99999999)
    hero.seals = safe_int(saved.seals, 0, 0, 9999)
    hero.ember = safe_int(saved.ember, 0, 0, 99999)
    hero.sword_oaths = safe_int(saved.sword_oaths, 0, 0, 999)
    hero.shield_oaths = safe_int(saved.shield_oaths, 0, 0, 999)
    local keys = type(saved.keys) == "table" and saved.keys or {}
    hero.keys.y = safe_int(keys.y, 0, 0, 9999)
    hero.keys.b = safe_int(keys.b, 0, 0, 9999)
    hero.keys.r = safe_int(keys.r, 0, 0, 9999)
    return hero
end

local function sanitize_tower(saved, tower_info)
    local tower = new_tower_state()
    if type(saved) ~= "table" then
        return tower
    end
    local floor_count = tower_info.floor_count
    tower.floor = safe_int(saved.floor, 1, 1, floor_count)
    tower.completed = saved.completed == true
    tower.hero = sanitize_hero(saved.hero)
    tower.steps = safe_int(saved.steps, 0, 0, 9999999)
    if type(saved.floors) == "table" then
        for floor = 1, floor_count do
            local entry = saved.floors[tostring(floor)]
            if type(entry) == "table" and valid_cells_string(entry.cells) then
                local position = safe_int(entry.pos, 1, 1, CELL_COUNT)
                local tile = entry.cells:sub(position, position)
                if valid_tile_symbol(tile) and tile ~= "#" then
                    tower.floors[tostring(floor)] = {
                        cells = entry.cells,
                        pos = position,
                    }
                end
            end
        end
    end
    if type(saved.tides) == "table" then
        for floor = 1, floor_count do
            local tide = tonumber(saved.tides[tostring(floor)])
            if tide == 0 or tide == 1 then
                tower.tides[tostring(floor)] = tide
            end
        end
    end
    return tower
end

local function sanitize_save_data(saved)
    local result = new_save_data()
    if type(saved) ~= "table" then
        return result
    end
    local saved_version = safe_int(saved.version, 1, 1, SAVE_VERSION)
    if type(saved.towers) == "table" then
        for _, tower_id in ipairs(TOWER_ORDER) do
            local tower_info = TOWERS[tower_id]
            if tower_info and tower_info.map_blob
                and type(saved.towers[tower_id]) == "table" then
                result.towers[tower_id] = sanitize_tower(
                    saved.towers[tower_id],
                    tower_info
                )
            end
        end
    end
    if saved_version < 2
        and result.towers.copper.floor < TOWERS.copper.floor_count then
        result.towers.copper.completed = false
    end
    if saved_version < 4
        and result.towers.mirror.floor < TOWERS.mirror.floor_count then
        result.towers.mirror.completed = false
    end
    if saved_version < 5
        and result.towers.gear.floor < TOWERS.gear.floor_count then
        result.towers.gear.completed = false
    end
    if saved_version < 6
        and result.towers.gear.floor < TOWERS.gear.floor_count then
        result.towers.gear.completed = false
    end
    if saved_version < 8
        and result.towers.sundial.floor < TOWERS.sundial.floor_count then
        result.towers.sundial.completed = false
    end
    if saved_version < 10
        and result.towers.oath.floor < TOWERS.oath.floor_count then
        result.towers.oath.completed = false
    end
    result.active_tower = "copper"
    return result
end

local function load_state()
    save_data = new_save_data()
    local raw = fs.read(SAVE_FILE)
    if not raw then
        return
    end
    local ok, decoded = pcall(json.decode, raw)
    if ok and type(decoded) == "table" then
        save_data = sanitize_save_data(decoded)
    end
end

local function parse_level(definition)
    local cells = {}
    local start_index = nil
    local packed = type(definition) == "string"
        and #definition == CELL_COUNT
    for row = 1, GRID_HEIGHT do
        local line
        if packed then
            local first = (row - 1) * GRID_WIDTH + 1
            line = definition:sub(first, first + GRID_WIDTH - 1)
        else
            line = type(definition) == "table" and definition[row] or nil
        end
        if type(line) ~= "string" or #line ~= GRID_WIDTH then
            return nil
        end
        for column = 1, GRID_WIDTH do
            local symbol = line:sub(column, column)
            if not valid_tile_symbol(symbol) and symbol ~= "@" then
                return nil
            end
            local index = index_of(row, column)
            if symbol == "@" then
                start_index = index
                cells[index] = "."
            else
                cells[index] = symbol
                if symbol == "<" and not start_index then
                    start_index = index
                end
            end
        end
    end
    if not start_index then
        return nil
    end
    return {
        cells = cells,
        start = start_index,
    }
end

local function get_level(floor)
    local definition = tower_map_definition(current_tower_id, floor)
    if not definition then
        return nil
    end
    return parse_level(definition)
end

local function cells_to_table(value)
    local result = {}
    for index = 1, CELL_COUNT do
        result[index] = value:sub(index, index)
    end
    return result
end

local function cells_to_string(cells)
    return table.concat(cells)
end

local function persist_current_floor()
    local tower = active_state()
    tower.floors[tostring(tower.floor)] = {
        cells = cells_to_string(current_cells),
        pos = current_pos,
    }
end

local function save_state()
    if screen == "game" and current_cells
        and #current_cells == CELL_COUNT then
        persist_current_floor()
    end
    local ok, encoded = pcall(json.encode, save_data)
    if ok and type(encoded) == "string" then
        pcall(fs.write, SAVE_FILE, encoded)
    end
end

local function load_current_floor()
    local tower = active_state()
    local floor = clamp(tower.floor, 1, tower_floor_count())
    tower.floor = floor
    local saved = tower.floors[tostring(floor)]
    if saved and valid_cells_string(saved.cells) then
        current_cells = cells_to_table(saved.cells)
        current_pos = safe_int(saved.pos, 1, 1, CELL_COUNT)
        if current_cells[current_pos] == "#" then
            local level = get_level(floor)
            current_pos = level and level.start or 1
        end
        return
    end
    local level = get_level(floor)
    current_cells = {}
    for index = 1, CELL_COUNT do
        current_cells[index] = level.cells[index]
    end
    current_pos = level.start
    persist_current_floor()
end

local function snapshot_tower()
    persist_current_floor()
    local tower = active_state()
    local floor_key = tostring(tower.floor)
    local entry = tower.floors[floor_key]
    local hero = tower.hero
    local tide = tower.tides[floor_key]
    return entry.cells .. "|" .. table.concat({
        tower.floor,
        tower.completed and 1 or 0,
        tower.steps,
        selected_index or 0,
        entry.pos,
        tide == nil and 2 or tide,
        hero.hp,
        hero.atk,
        hero.def,
        hero.gold,
        hero.seals,
        hero.ember,
        hero.sword_oaths,
        hero.shield_oaths,
        hero.keys.y,
        hero.keys.b,
        hero.keys.r,
    }, ",")
end

local function push_undo()
    undo_stack[#undo_stack + 1] = snapshot_tower()
    if #undo_stack > UNDO_LIMIT then
        table.remove(undo_stack, 1)
    end
end

local function restore_snapshot(packed)
    local bar = type(packed) == "string"
        and packed:find("|", 1, true) or nil
    if not bar then
        return false
    end
    local cells = packed:sub(1, bar - 1)
    local values = {}
    for value in packed:sub(bar + 1):gmatch("[^,]+") do
        values[#values + 1] = tonumber(value)
    end
    if #values ~= 17 then
        return false
    end
    local tower = active_state()
    local floor = values[1]
    local floor_key = tostring(floor)
    tower.floor = floor
    tower.completed = values[2] == 1
    tower.steps = values[3]
    tower.hero = {
        hp = values[7],
        atk = values[8],
        def = values[9],
        gold = values[10],
        seals = values[11],
        ember = values[12],
        sword_oaths = values[13],
        shield_oaths = values[14],
        keys = {y = values[15], b = values[16], r = values[17]},
    }
    tower.floors[floor_key] = {cells = cells, pos = values[5]}
    if values[6] == 2 then
        tower.tides[floor_key] = nil
    else
        tower.tides[floor_key] = values[6]
    end
    load_current_floor()
    selected_index = values[4] ~= 0 and values[4] or current_pos
    return true
end

local function current_tide()
    local tower = active_state()
    return tower.tides[tostring(tower.floor)] or 0
end

local function gears_open()
    for index = 1, CELL_COUNT do
        if current_cells[index] == "q" then
            return true
        end
    end
    return false
end

local function enemy_for(symbol)
    return ENEMIES[symbol]
end

local function battle_loss(hero, enemy)
    local hero_damage = math.max(1, hero.atk - enemy.def)
    local hits = math.max(1, math.ceil(enemy.hp / hero_damage))
    local enemy_damage = math.max(0, enemy.atk - hero.def)
    return math.max(0, hits - 1) * enemy_damage
end

local function selected_tile()
    return current_cells[selected_index] or "."
end

local function update_toast(text)
    message_text = text
end

local function open_tower(tower_id)
    local tower_info = TOWERS[tower_id]
    if not tower_info or not tower_info.available then
        home_message = tower_info
            and ("《" .. tower_info.name .. "》将在后续阶段开放")
            or "这座塔暂未开放"
        return false
    end
    current_tower_id = tower_id
    screen = "game"
    overlay = nil
    undo_stack = {}
    action_counter = 0
    shop_message = ""
    oath_tile_index = nil
    local tower = active_state()
    load_current_floor()
    selected_index = current_pos
    if tower.completed then
        overlay = "complete"
        message_text = tower_info.name .. "已通关"
    else
        message_text = tower_floor_hint(tower_id, tower.floor)
    end
    return true
end

local function reset_active_tower()
    save_data.towers[current_tower_id] = new_tower_state()
    undo_stack = {}
    action_counter = 0
    overlay = nil
    oath_tile_index = nil
    screen = "game"
    load_current_floor()
    selected_index = current_pos
    message_text = tower_floor_hint(current_tower_id, 1)
    save_state()
end

local function color_name(symbol)
    symbol = string.lower(symbol)
    if symbol == "y" then
        return "黄"
    elseif symbol == "b" then
        return "蓝"
    end
    return "红"
end

local function final_boss_alive()
    local boss = current_tower_info().final_boss
    if not boss then
        return false
    end
    for index = 1, CELL_COUNT do
        if current_cells[index] == boss then
            return true
        end
    end
    return false
end

local function tile_summary(index)
    local symbol = current_cells[index] or "#"
    local tower = active_state()
    local hero = tower.hero
    if index == current_pos then
        return "勇者", "生命 " .. hero.hp .. " · 攻击 " .. hero.atk
            .. " · 防御 " .. hero.def, "当前位置"
    end
    if symbol == "#" then
        return "石墙", "无法通过的塔墙", "阻挡"
    elseif symbol == "." then
        return "石阶地面", "可以通行", ""
    elseif symbol == "<" then
        return "下行楼梯", "走上去会回到下一层塔", "换层"
    elseif symbol == ">" then
        local info = current_tower_info()
        if tower.floor == tower_floor_count() then
            if final_boss_alive() then
                local enemy = ENEMIES[info.final_boss]
                return "塔顶光门",
                    "先击败" .. (enemy and enemy.name or "塔顶守卫")
                        .. "，再踏入光门",
                    "未封印"
            end
            return "塔顶光门", "踏入光门完成" .. info.name, "通关"
        end
        return "上行楼梯", "走上去会前往更高一层", "换层"
    elseif symbol == "Y" or symbol == "B" or symbol == "R" then
        local kind = string.lower(symbol)
        return color_name(symbol) .. "门",
            "需要并消耗一把" .. color_name(symbol) .. "钥匙",
            "持有 " .. hero.keys[kind]
    elseif symbol == "y" or symbol == "b" or symbol == "r" then
        return color_name(symbol) .. "钥匙", "拾取后钥匙 +1", "消耗品"
    elseif symbol == "a" then
        return "红晶石", "永久攻击 +2", "成长"
    elseif symbol == "d" then
        return "蓝晶石", "永久防御 +2", "成长"
    elseif symbol == "h" then
        return "暖泉药水", "恢复 300 生命", "恢复"
    elseif symbol == "W" then
        return "潮印", "拾取后潮印 +1，可用于开启镜门",
            "持有 " .. hero.seals
    elseif symbol == "f" then
        return "晷火种", "拾取后晷火 +1，可用于突破烬火结界",
            "持有 " .. hero.ember
    elseif symbol == "e" then
        local cost = sundial_breaker_cost(tower.floor)
        local ready = hero.ember >= cost
        return "烬火结界", "穿过需消耗 " .. cost .. " 晷火",
            ready and "可突破" or "晷火不足"
    elseif symbol == "I" then
        local badge = hero.seals > 0 and ("持有 " .. hero.seals) or "需要潮印"
        return "镜门", "穿过会消耗一枚潮印", badge
    elseif symbol == "T" then
        local tide = current_tide()
        return "潮眼",
            "踩上去切换本层潮位：浅滩走低潮，镜桥走高潮",
            tide == 1 and "当前 高潮" or "当前 低潮"
    elseif symbol == "~" then
        local high = current_tide() == 1
        return "镜桥",
            high and "高潮已接通，可以通过" or "低潮断开，踩潮眼升高潮",
            high and "已接通" or "低潮断开"
    elseif symbol == "_" then
        local low = current_tide() == 0
        return "浅滩",
            low and "低潮已露出，可以通过" or "高潮淹没，需要切回低潮",
            low and "已露出" or "高潮淹没"
    elseif symbol == "c" then
        return "机关箱", "撞向它会向前推动一格，可压住压力板", "可推动"
    elseif symbol == "q" then
        return "压板机关箱", "正压住压力板，本层联动闸已开启", "闸已开启"
    elseif symbol == "p" then
        return "压力板", "把机关箱推上来即可开启本层联动闸", "机关"
    elseif symbol == "k" then
        local open = gears_open()
        return "联动闸",
            open and "机关箱正压住压力板，联动闸已开启" or "需要机关箱压住压力板才会开启",
            open and "已开启" or "关闭"
    elseif symbol == "g" then
        local gold = economy_for_floor(tower.floor).small_gold
        return "钱袋", "获得 " .. gold .. " 金币", "补给"
    elseif symbol == "G" then
        local gold = economy_for_floor(tower.floor).large_gold
        return "满钱箱", "获得 " .. gold .. " 金币", "补给"
    elseif symbol == "i" then
        return "双誓碑",
            "选择永久誓约：剑誓攻击 +5，或盾誓防御 +5",
            "剑 " .. hero.sword_oaths .. " 盾 " .. hero.shield_oaths
    elseif symbol == "j" then
        local open = hero.sword_oaths > 0
        return "剑誓门",
            open and "已立剑誓，可以通过" or "需要先立下剑誓才能通过",
            open and "已开启" or "需要剑誓"
    elseif symbol == "n" then
        local open = hero.shield_oaths > 0
        return "盾誓门",
            open and "已立盾誓，可以通过" or "需要先立下盾誓才能通过",
            open and "已开启" or "需要盾誓"
    elseif symbol == "S" then
        return "行商", "可用金币强化属性，离开后仍会留在这里", "交易"
    elseif ENEMIES[symbol] then
        local enemy = ENEMIES[symbol]
        local loss = battle_loss(hero, enemy)
        local verdict = loss >= hero.hp and "无法战胜" or ("预计损失 " .. loss)
        return enemy.name .. "（" .. symbol .. "）",
            "生命 " .. enemy.hp .. " · 攻 " .. enemy.atk
                .. " · 防 " .. enemy.def .. " · 金 " .. enemy.gold,
            verdict
    end
    return "未知", "", ""
end

local function complete_tower()
    local tower = active_state()
    local info = current_tower_info()
    local enemy = ENEMIES[info.final_boss]
    tower.completed = true
    persist_current_floor()
    overlay = "complete"
    message_text = "击败" .. (enemy and enemy.name or "塔顶守卫")
        .. "，完成" .. info.name
    selected_index = current_pos
    save_state()
end

local function enter_floor(target_floor, direction)
    local tower = active_state()
    persist_current_floor()
    tower.floor = target_floor
    local saved = tower.floors[tostring(target_floor)]
    if not saved then
        local level = get_level(target_floor)
        local cells = {}
        for index = 1, CELL_COUNT do
            cells[index] = level.cells[index]
        end
        tower.floors[tostring(target_floor)] = {
            cells = cells_to_string(cells),
            pos = level.start,
        }
    end
    load_current_floor()
    selected_index = current_pos
    if direction == "up" then
        message_text = "抵达 " .. target_floor .. " 层 · "
            .. tower_floor_title(current_tower_id, target_floor)
    else
        message_text = "回到 " .. target_floor .. " 层 · "
            .. tower_floor_title(current_tower_id, target_floor)
    end
    action_counter = 0
    save_state()
end

local function collect_consumable(symbol)
    local tower = active_state()
    local hero = tower.hero
    local economy = economy_for_floor(tower.floor)
    if symbol == "y" or symbol == "b" or symbol == "r" then
        hero.keys[symbol] = hero.keys[symbol] + 1
        return "拾取" .. color_name(symbol) .. "钥匙"
    elseif symbol == "W" then
        hero.seals = hero.seals + 1
        return "拾取潮印：当前 " .. hero.seals .. " 枚"
    elseif symbol == "f" then
        hero.ember = hero.ember + 1
        return "晷火种：晷火 +1（当前 " .. hero.ember .. "）"
    elseif symbol == "a" then
        hero.atk = hero.atk + 2
        return "红晶石：攻击 +2"
    elseif symbol == "d" then
        hero.def = hero.def + 2
        return "蓝晶石：防御 +2"
    elseif symbol == "h" then
        hero.hp = hero.hp + 300
        return "暖泉药水：生命 +300"
    elseif symbol == "g" then
        hero.gold = hero.gold + economy.small_gold
        return "钱袋：金币 +" .. economy.small_gold
    elseif symbol == "G" then
        hero.gold = hero.gold + economy.large_gold
        return "满钱箱：金币 +" .. economy.large_gold
    end
    return ""
end

local function attempt_move(direction)
    if screen ~= "game" or overlay then
        return "none"
    end
    local row, column = position_of(current_pos)
    local dr, dc = direction_delta(direction)
    local next_row = row + dr
    local next_column = column + dc
    if next_row < 1 or next_row > GRID_HEIGHT
        or next_column < 1 or next_column > GRID_WIDTH then
        selected_index = current_pos
        message_text = "前方无法通行"
        return "inspect"
    end
    local next_index = index_of(next_row, next_column)
    local symbol = current_cells[next_index]
    local tower = active_state()
    local hero = tower.hero
    if symbol == "#" then
        selected_index = current_pos
        message_text = "石墙挡住了去路"
        return "inspect"
    end

    if symbol == "~" and current_tide() ~= 1 then
        selected_index = next_index
        message_text = "镜桥在低潮断开，需要先升高潮"
        return "inspect"
    end
    if symbol == "_" and current_tide() ~= 0 then
        selected_index = next_index
        message_text = "浅滩被高潮淹没，需要切回低潮"
        return "inspect"
    end
    if symbol == "I" then
        selected_index = next_index
        if hero.seals <= 0 then
            message_text = "需要一枚潮印才能打开镜门"
            return "inspect"
        end
        push_undo()
        hero.seals = hero.seals - 1
        tower.steps = tower.steps + 1
        current_cells[next_index] = "."
        current_pos = next_index
        selected_index = next_index
        message_text = "消耗一枚潮印，镜门化作石阶"
        action_counter = action_counter + 1
        save_state()
        return "move"
    end
    if symbol == "T" then
        push_undo()
        tower.steps = tower.steps + 1
        current_pos = next_index
        selected_index = next_index
        local next_tide = current_tide() == 1 and 0 or 1
        tower.tides[tostring(tower.floor)] = next_tide
        if next_tide == 1 then
            message_text = "潮眼转动：进入高潮，镜桥接通"
        else
            message_text = "潮眼转动：回到低潮，浅滩露出"
        end
        action_counter = action_counter + 1
        save_state()
        return "move"
    end

    if symbol == "k" and not gears_open() then
        selected_index = next_index
        message_text = "联动闸尚未开启，需要机关箱压住压力板"
        return "inspect"
    end
    if symbol == "c" or symbol == "q" then
        selected_index = next_index
        local dest_row = next_row + dr
        local dest_column = next_column + dc
        if dest_row < 1 or dest_row > GRID_HEIGHT
            or dest_column < 1 or dest_column > GRID_WIDTH then
            message_text = "机关箱前方被挡住，推不动"
            return "inspect"
        end
        local dest_index = index_of(dest_row, dest_column)
        local destination = current_cells[dest_index]
        if destination ~= "." and destination ~= "p" then
            message_text = "机关箱只能推到空地或压力板上"
            return "inspect"
        end
        push_undo()
        tower.steps = tower.steps + 1
        current_cells[next_index] = symbol == "c" and "." or "p"
        current_cells[dest_index] = destination == "p" and "q" or "c"
        current_pos = next_index
        selected_index = next_index
        if destination == "p" then
            message_text = "机关箱压住压力板，联动闸开启"
        else
            message_text = "推动机关箱：再找机会把它推上压力板"
        end
        action_counter = action_counter + 1
        save_state()
        return "move"
    end

    if symbol == "e" then
        selected_index = next_index
        local cost = sundial_breaker_cost(tower.floor)
        if hero.ember < cost then
            message_text = "晷火不足：结界需要 " .. cost
                .. "，当前 " .. hero.ember
            return "inspect"
        end
        push_undo()
        hero.ember = hero.ember - cost
        tower.steps = tower.steps + 1
        current_cells[next_index] = "."
        current_pos = next_index
        selected_index = next_index
        message_text = "消耗 " .. cost .. " 晷火，烬火结界消散"
        action_counter = action_counter + 1
        save_state()
        return "move"
    end

    if symbol == "j" and hero.sword_oaths <= 0 then
        selected_index = next_index
        message_text = "需要先立下剑誓，才能通过剑誓门"
        return "inspect"
    end
    if symbol == "n" and hero.shield_oaths <= 0 then
        selected_index = next_index
        message_text = "需要先立下盾誓，才能通过盾誓门"
        return "inspect"
    end

    if ENEMIES[symbol] then
        local enemy = ENEMIES[symbol]
        local loss = battle_loss(hero, enemy)
        selected_index = next_index
        if loss >= hero.hp then
            message_text = "无法战胜：预计损失 " .. loss .. " 生命"
            return "inspect"
        end
        push_undo()
        hero.hp = hero.hp - loss
        hero.gold = hero.gold + enemy.gold
        if current_tower_id == "sundial" then
            hero.ember = hero.ember + 1
        end
        tower.steps = tower.steps + 1
        current_cells[next_index] = "."
        current_pos = next_index
        selected_index = next_index
        if current_tower_id == "sundial" then
            message_text = "击败" .. enemy.name .. "：-" .. loss
                .. " 血，+" .. enemy.gold .. "金 晷火+1"
        else
            message_text = "击败" .. enemy.name .. "：-" .. loss
                .. " 生命，+" .. enemy.gold .. " 金"
        end
        action_counter = action_counter + 1
        save_state()
        return "move"
    end

    if symbol == "Y" or symbol == "B" or symbol == "R" then
        local key_kind = string.lower(symbol)
        selected_index = next_index
        if hero.keys[key_kind] <= 0 then
            message_text = "需要一把" .. color_name(symbol) .. "钥匙"
            return "inspect"
        end
        push_undo()
        hero.keys[key_kind] = hero.keys[key_kind] - 1
        tower.steps = tower.steps + 1
        current_cells[next_index] = "."
        current_pos = next_index
        selected_index = next_index
        message_text = "使用" .. color_name(symbol) .. "钥匙打开了"
            .. color_name(symbol) .. "门"
        action_counter = action_counter + 1
        save_state()
        return "move"
    end

    if symbol == "<" or symbol == ">" then
        local info = current_tower_info()
        if symbol == ">" and tower.floor == tower_floor_count()
            and final_boss_alive() then
            selected_index = next_index
            local boss = ENEMIES[info.final_boss]
            message_text = (boss and boss.name or "塔顶守卫")
                .. "仍守着出口，先击败它"
            return "inspect"
        end
        push_undo()
        tower.steps = tower.steps + 1
        current_pos = next_index
        selected_index = next_index
        action_counter = action_counter + 1
        if symbol == ">" and tower.floor == tower_floor_count() then
            complete_tower()
            return "page"
        end
        if symbol == ">" then
            enter_floor(tower.floor + 1, "up")
        else
            enter_floor(tower.floor - 1, "down")
        end
        return "page"
    end

    push_undo()
    tower.steps = tower.steps + 1
    current_pos = next_index
    selected_index = next_index
    if symbol == "i" then
        oath_tile_index = next_index
        message_text = "双誓碑：选择剑誓或盾誓"
        overlay = "oath"
        action_counter = action_counter + 1
        save_state()
        return "page"
    end
    if symbol == "S" then
        shop_message = "行商摊开了三张强化牌"
        message_text = "行商：金币可以换成永久属性"
        overlay = "shop"
        action_counter = action_counter + 1
        save_state()
        return "page"
    end
    local collected = collect_consumable(symbol)
    if collected ~= "" then
        current_cells[next_index] = "."
        message_text = collected
    else
        message_text = tower_floor_hint(current_tower_id, tower.floor)
    end
    action_counter = action_counter + 1
    save_state()
    return "move"
end

local function buy_shop_item(kind)
    if overlay ~= "shop" then
        return false
    end
    if kind ~= "atk" and kind ~= "def" and kind ~= "hp" then
        return false
    end
    local tower = active_state()
    local hero = tower.hero
    local economy = economy_for_floor(tower.floor)
    local cost = shop_cost(economy, kind)
    if not cost then
        return false
    end
    if hero.gold < cost then
        shop_message = "金币不足，还差 " .. (cost - hero.gold)
        return false
    end
    push_undo()
    hero.gold = hero.gold - cost
    if kind == "atk" then
        hero.atk = hero.atk + 2
        shop_message = "已磨砺武器：攻击 +2"
    elseif kind == "def" then
        hero.def = hero.def + 2
        shop_message = "已加固护甲：防御 +2"
    else
        hero.hp = hero.hp + economy.hp_gain
        shop_message = "已饮下热汤：生命 +" .. economy.hp_gain
    end
    message_text = shop_message
    save_state()
    return true
end

local function close_shop()
    if overlay ~= "shop" then
        return
    end
    overlay = nil
    message_text = shop_message
    selected_index = current_pos
end

local function choose_oath(kind)
    if overlay ~= "oath" then
        return false
    end
    if kind ~= "sword" and kind ~= "shield" then
        return false
    end
    if not oath_tile_index or current_cells[oath_tile_index] ~= "i" then
        overlay = nil
        oath_tile_index = nil
        return false
    end
    local tower = active_state()
    local hero = tower.hero
    push_undo()
    current_cells[oath_tile_index] = "."
    if kind == "sword" then
        hero.atk = hero.atk + 5
        hero.sword_oaths = hero.sword_oaths + 1
        message_text = "立下剑誓：攻击 +5（剑誓 "
            .. hero.sword_oaths .. "）"
    else
        hero.def = hero.def + 5
        hero.shield_oaths = hero.shield_oaths + 1
        message_text = "立下盾誓：防御 +5（盾誓 "
            .. hero.shield_oaths .. "）"
    end
    overlay = nil
    oath_tile_index = nil
    selected_index = current_pos
    save_state()
    return true
end

local function close_oath()
    if overlay ~= "oath" then
        return
    end
    overlay = nil
    oath_tile_index = nil
    message_text = "暂未立誓，可稍后再登双誓碑"
    selected_index = current_pos
end

local function undo_action()
    if screen ~= "game" or overlay then
        return false
    end
    if #undo_stack == 0 then
        message_text = "还没有可撤销的步骤"
        return false
    end
    local snapshot = table.remove(undo_stack)
    if not restore_snapshot(snapshot) then
        message_text = "撤销记录已损坏"
        return false
    end
    message_text = "已撤销上一步"
    selected_index = current_pos
    save_state()
    return true
end

local function box(x, y, w, h)
    return {x = x, y = y, w = w, h = h}
end

local function contains(region, x, y)
    return region
        and x >= region.x
        and x <= region.x + region.w
        and y >= region.y
        and y <= region.y + region.h
end

local function layout_game_portrait(W, H)
    local margin = 20
    local stats_y = 80
    local stats_h = 72
    local stats_gap = 8
    local stats_w = math.floor(
        (W - margin * 2 - stats_gap * 3) / 4
    )
    ui.panel = box(margin, 70, W - margin * 2, H - 90)
    ui.back = box(margin, 14, 60, 56)
    ui.help = box(W - margin - 60, 14, 60, 56)
    ui.title = box(92, 12, W - 184, 60)
    ui.stats = {}
    for index = 1, 4 do
        ui.stats[index] = box(
            margin + (index - 1) * (stats_w + stats_gap),
            stats_y,
            stats_w,
            stats_h
        )
    end
    ui.keys = box(margin, 160, W - margin * 2, 38)
    ui.board = box(
        math.floor((W - BOARD_SIZE) / 2),
        212,
        BOARD_SIZE,
        BOARD_SIZE
    )
    ui.inspector = box(margin, 814, W - margin * 2, 100)
    local controls_top = H - 264
    local half_gap = 20
    local half_w = math.floor((W - margin * 2 - half_gap) / 2)
    local left_x = margin
    local right_x = margin + half_w + half_gap
    local button_size = 74
    local button_gap = 8
    local total = button_size * 3 + button_gap * 2
    local dpad_x = left_x + math.floor((half_w - total) / 2)
    local dpad_top = controls_top
    ui.up = box(
        dpad_x + button_size + button_gap,
        dpad_top,
        button_size,
        button_size
    )
    ui.left = box(
        dpad_x,
        dpad_top + button_size + button_gap,
        button_size,
        button_size
    )
    ui.center = box(
        dpad_x + button_size + button_gap,
        dpad_top + button_size + button_gap,
        button_size,
        button_size
    )
    ui.right = box(
        dpad_x + (button_size + button_gap) * 2,
        dpad_top + button_size + button_gap,
        button_size,
        button_size
    )
    ui.down = box(
        dpad_x + button_size + button_gap,
        dpad_top + (button_size + button_gap) * 2,
        button_size,
        button_size
    )
    ui.undo = box(
        right_x + math.floor((half_w - 156) / 2),
        controls_top + 78,
        156,
        76
    )
    ui.undo_caption = box(right_x, controls_top + 166, half_w, 52)
    ui.hud_region = box(0, 70, W, 136)
    ui.board_region = box(
        ui.board.x - 6,
        ui.board.y - 6,
        ui.board.w + 12,
        ui.board.h + 12
    )
    ui.inspector_region = box(
        ui.inspector.x - 4,
        ui.inspector.y - 4,
        ui.inspector.w + 8,
        ui.inspector.h + 8
    )
end

local function layout_game_landscape(W, H)
    local panel_w = 408
    local column_gap = 22
    local total_w = panel_w + column_gap + BOARD_SIZE
    local start_x = math.floor((W - total_w) / 2)
    local board_y = math.floor((H - BOARD_SIZE) / 2)
    ui.panel = box(start_x, 18, panel_w, H - 36)
    ui.back = box(start_x, 18, 58, 54)
    ui.help = box(start_x + panel_w - 58, 18, 58, 54)
    ui.title = box(start_x + 72, 16, panel_w - 144, 58)
    local stats_y = 84
    local stats_h = 70
    local stats_gap = 8
    local stats_w = math.floor((panel_w - stats_gap * 3) / 4)
    ui.stats = {}
    for index = 1, 4 do
        ui.stats[index] = box(
            start_x + (index - 1) * (stats_w + stats_gap),
            stats_y,
            stats_w,
            stats_h
        )
    end
    ui.keys = box(start_x, 162, panel_w, 38)
    ui.board = box(
        start_x + panel_w + column_gap,
        board_y,
        BOARD_SIZE,
        BOARD_SIZE
    )
    ui.inspector = box(start_x, 208, panel_w, 128)

    local controls_top = 426
    local button_size = 74
    local button_gap = 8
    local total = button_size * 3 + button_gap * 2
    local dpad_x = start_x + math.floor((panel_w - total) / 2)
    ui.up = box(
        dpad_x + button_size + button_gap,
        controls_top,
        button_size,
        button_size
    )
    ui.left = box(
        dpad_x,
        controls_top + button_size + button_gap,
        button_size,
        button_size
    )
    ui.center = box(
        dpad_x + button_size + button_gap,
        controls_top + button_size + button_gap,
        button_size,
        button_size
    )
    ui.right = box(
        dpad_x + (button_size + button_gap) * 2,
        controls_top + button_size + button_gap,
        button_size,
        button_size
    )
    ui.down = box(
        dpad_x + button_size + button_gap,
        controls_top + (button_size + button_gap) * 2,
        button_size,
        button_size
    )
    ui.undo = box(
        start_x + 264,
        348,
        144,
        60
    )
    ui.undo_caption = box(start_x, 348, 232, 60)
    ui.hud_region = box(
        start_x - 6,
        72,
        panel_w + 12,
        H - 96
    )
    ui.board_region = box(
        ui.board.x - 6,
        ui.board.y - 6,
        ui.board.w + 12,
        ui.board.h + 12
    )
    ui.inspector_region = box(
        ui.inspector.x - 4,
        ui.inspector.y - 4,
        ui.inspector.w + 8,
        ui.inspector.h + 8
    )
end

local function layout_home(W, H)
    ui.home_cards = {}
    if W <= H then
        local x = 22
        local width = W - 44
        local top = 128
        local bottom = H - 128
        local gap = 12
        local card_h = math.floor((bottom - top - gap * 4) / 5)
        for index, tower_id in ipairs(TOWER_ORDER) do
            ui.home_cards[index] = {
                tower_id = tower_id,
                box = box(
                    x,
                    top + (index - 1) * (card_h + gap),
                    width,
                    card_h
                ),
            }
        end
        ui.home_help = box(22, H - 102, 196, 64)
        ui.home_note = box(232, H - 102, W - 254, 64)
        ui.home_featured = nil
    else
        ui.home_featured = box(28, 104, 420, H - 132)
        local grid_x = 472
        local grid_y = 104
        local grid_gap = 16
        local card_w = math.floor((W - grid_x - 28 - grid_gap) / 2)
        local card_h = math.floor((H - grid_y - 28 - grid_gap) / 2)
        for index, tower_id in ipairs(TOWER_ORDER) do
            if index == 1 then
                ui.home_cards[index] = {
                    tower_id = tower_id,
                    box = ui.home_featured,
                }
            else
                local slot = index - 2
                local column = slot % 2
                local row = math.floor(slot / 2)
                ui.home_cards[index] = {
                    tower_id = tower_id,
                    box = box(
                        grid_x + column * (card_w + grid_gap),
                        grid_y + row * (card_h + grid_gap),
                        card_w,
                        card_h
                    ),
                }
            end
        end
        ui.home_help = box(
            ui.home_featured.x + 20,
            ui.home_featured.y + ui.home_featured.h - 78,
            176,
            56
        )
        ui.home_note = box(
            ui.home_featured.x + 20,
            ui.home_featured.y + ui.home_featured.h - 138,
            ui.home_featured.w - 40,
            46
        )
    end
end

local function layout_help(W, H)
    ui.help_back = box(20, 14, 60, 56)
    ui.help_cards = {}
    if W <= H then
        local x = 22
        local width = W - 44
        local top = 104
        local count = #HELP_ITEMS
        local gap = 10
        local card_h = math.floor(
            (H - 28 - top - gap * (count - 1)) / count
        )
        for index = 1, count do
            ui.help_cards[index] = box(
                x,
                top + (index - 1) * (card_h + gap),
                width,
                card_h
            )
        end
    else
        local grid_gap_x = 16
        local grid_gap_y = 12
        local x = 24
        local top = 92
        local width = math.floor((W - x * 2 - grid_gap_x) / 2)
        local rows = math.ceil(#HELP_ITEMS / 2)
        local height = math.floor(
            (H - top - 24 - grid_gap_y * (rows - 1)) / rows
        )
        for index = 1, #HELP_ITEMS do
            local slot = index - 1
            local column = slot % 2
            local row = math.floor(slot / 2)
            ui.help_cards[index] = box(
                x + column * (width + grid_gap_x),
                top + row * (height + grid_gap_y),
                width,
                height
            )
        end
    end
end

local function layout_shop(W, H)
    local modal_w
    local modal_h
    local modal_y
    if W <= H then
        modal_w = W - 80
        modal_h = 590
        modal_y = math.floor((H - modal_h) / 2)
    else
        modal_w = 570
        modal_h = 540
        modal_y = math.floor((H - modal_h) / 2)
    end
    local modal_x = math.floor((W - modal_w) / 2)
    ui.shop_box = box(modal_x, modal_y, modal_w, modal_h)
    ui.shop_options = {}
    local option_x = modal_x + 30
    local option_w = modal_w - 60
    local option_h = 78
    local start_y = modal_y + 144
    for index = 1, 3 do
        ui.shop_options[index] = box(
            option_x,
            start_y + (index - 1) * (option_h + 14),
            option_w,
            option_h
        )
    end
    ui.shop_close = box(
        modal_x + 30,
        modal_y + modal_h - 86,
        modal_w - 60,
        56
    )
end

local function layout_oath(W, H)
    local modal_w = W <= H and (W - 90) or 530
    local modal_h = W <= H and 430 or 410
    local modal_x = math.floor((W - modal_w) / 2)
    local modal_y = math.floor((H - modal_h) / 2)
    ui.oath_box = box(modal_x, modal_y, modal_w, modal_h)
    ui.oath_options = {}
    local option_x = modal_x + 28
    local option_w = modal_w - 56
    local option_h = 86
    local start_y = modal_y + 128
    for index = 1, 2 do
        ui.oath_options[index] = box(
            option_x,
            start_y + (index - 1) * (option_h + 14),
            option_w,
            option_h
        )
    end
    ui.oath_close = box(
        modal_x + 28,
        modal_y + modal_h - 76,
        modal_w - 56,
        52
    )
end

local function layout_complete(W, H)
    local modal_w = W <= H and (W - 48) or 650
    local modal_h = W <= H and 690 or (H - 104)
    local modal_x = math.floor((W - modal_w) / 2)
    local modal_y = math.floor((H - modal_h) / 2)
    ui.complete_box = box(modal_x, modal_y, modal_w, modal_h)
    local gap = 16
    local button_w = math.floor((modal_w - 48 - gap) / 2)
    local button_y = modal_y + modal_h - 102
    ui.complete_home = box(
        modal_x + 24,
        button_y,
        button_w,
        68
    )
    ui.complete_restart = box(
        modal_x + 24 + button_w + gap,
        button_y,
        button_w,
        68
    )
end

local function layout_reset_confirm(W, H)
    local modal_w = W <= H and (W - 64) or 600
    local modal_h = 344
    local modal_x = math.floor((W - modal_w) / 2)
    local modal_y = math.floor((H - modal_h) / 2)
    ui.confirm_box = box(modal_x, modal_y, modal_w, modal_h)
    local gap = 16
    local button_w = math.floor((modal_w - 48 - gap) / 2)
    local button_y = modal_y + modal_h - 94
    ui.confirm_cancel = box(
        modal_x + 24,
        button_y,
        button_w,
        62
    )
    ui.confirm_reset = box(
        modal_x + 24 + button_w + gap,
        button_y,
        button_w,
        62
    )
end

local function layout()
    ui.W, ui.H = gfx.size()
    ui.landscape = ui.W > ui.H
    ui.toolbar_y = 12
    if screen == "home" then
        layout_home(ui.W, ui.H)
    elseif screen == "help" then
        layout_help(ui.W, ui.H)
    else
        if ui.landscape then
            layout_game_landscape(ui.W, ui.H)
        else
            layout_game_portrait(ui.W, ui.H)
        end
        if overlay == "shop" then
            layout_shop(ui.W, ui.H)
        elseif overlay == "oath" then
            layout_oath(ui.W, ui.H)
        elseif overlay == "complete" then
            layout_complete(ui.W, ui.H)
        elseif overlay == "reset_confirm" then
            layout_reset_confirm(ui.W, ui.H)
        end
    end
end

local function update_keys()
    if screen == "home" then
        local W, H = gfx.size()
        local landscape = W > H
        local left_label = "玩法"
        local right_label = "退出"
        if landscape then
            sys.keys(right_label, left_label)
        else
            sys.keys(left_label, right_label)
        end
        return
    end

    local left_label = "返回"
    local right_label = nil
    if screen == "help" then
        left_label = "返回"
    elseif overlay == "shop" then
        left_label = "离开"
    elseif overlay == "oath" then
        left_label = "暂缓"
    elseif overlay == "complete" then
        left_label = "选塔"
        right_label = "重来"
    elseif overlay == "reset_confirm" then
        left_label = "取消"
        right_label = "确认"
    elseif screen == "game" then
        left_label = "选塔"
        right_label = "说明"
    end

    local left_key, right_key = 0, 2
    if ui.landscape then
        left_key, right_key = 2, 0
    end
    local labels = {}
    labels[left_key] = left_label
    labels[right_key] = right_label
    sys.keys(labels[0], labels[2])
end

local function wrap_text(content, size, bold, max_width, max_lines)
    local lines = {}
    local current = ""
    local index = 1
    local length = #content
    while index <= length do
        local byte = content:byte(index)
        local char_length = 1
        if byte >= 240 then
            char_length = 4
        elseif byte >= 224 then
            char_length = 3
        elseif byte >= 192 then
            char_length = 2
        end
        local character = content:sub(index, index + char_length - 1)
        local candidate = current .. character
        if current ~= "" and text_width(candidate, size, bold) > max_width then
            lines[#lines + 1] = current
            if max_lines and #lines >= max_lines then
                return lines
            end
            current = character
        else
            current = candidate
        end
        index = index + char_length
    end
    if current ~= "" and (not max_lines or #lines < max_lines) then
        lines[#lines + 1] = current
    end
    return lines
end

local function draw_wrapped(content, x, y, size, bold, color,
    max_width, line_gap, max_lines)
    local lines = wrap_text(content, size, bold, max_width, max_lines)
    local line_height = math.floor(size * 1.15) + (line_gap or 4)
    for index, line in ipairs(lines) do
        gfx.text(x, y + (index - 1) * line_height, line, size, bold, color, 0)
    end
    return y + #lines * line_height
end

local function draw_panel(region, fill, border, radius, stroke)
    gfx.rrect(region.x, region.y, region.w, region.h,
        radius or 18, fill or G.SURFACE)
    if border then
        gfx.ring(region.x, region.y, region.w, region.h,
            radius or 18, stroke or 2, border)
    end
end

local function draw_chevron(center_x, center_y, direction, arm, color, stroke)
    stroke = stroke or 4
    if direction == "left" then
        gfx.line(center_x + arm * 0.55, center_y - arm,
            center_x - arm * 0.45, center_y, stroke, color)
        gfx.line(center_x - arm * 0.45, center_y,
            center_x + arm * 0.55, center_y + arm, stroke, color)
    elseif direction == "right" then
        gfx.line(center_x - arm * 0.55, center_y - arm,
            center_x + arm * 0.45, center_y, stroke, color)
        gfx.line(center_x + arm * 0.45, center_y,
            center_x - arm * 0.55, center_y + arm, stroke, color)
    elseif direction == "up" then
        gfx.line(center_x - arm, center_y + arm * 0.55,
            center_x, center_y - arm * 0.45, stroke, color)
        gfx.line(center_x, center_y - arm * 0.45,
            center_x + arm, center_y + arm * 0.55, stroke, color)
    else
        gfx.line(center_x - arm, center_y - arm * 0.55,
            center_x, center_y + arm * 0.45, stroke, color)
        gfx.line(center_x, center_y + arm * 0.45,
            center_x + arm, center_y - arm * 0.55, stroke, color)
    end
end

local function draw_back_button(region, label)
    draw_panel(region, G.SURFACE, G.LINE, region.h / 2, 2)
    if label then
        gfx.text(
            region.x + region.w / 2,
            region.y + math.floor((region.h - label.size * 1.15) / 2),
            label.text,
            label.size,
            true,
            G.INK,
            1
        )
    else
        draw_chevron(
            region.x + region.w / 2,
            region.y + region.h / 2,
            "left",
            math.floor(region.h * 0.2),
            G.INK,
            4
        )
    end
end

local function draw_help_button(region)
    draw_panel(region, G.SURFACE, G.LINE, region.h / 2, 2)
    gfx.text(
        region.x + region.w / 2,
        region.y + math.floor((region.h - 28) / 2),
        "?",
        28,
        true,
        G.INK,
        1
    )
end

local function draw_page_header(title, subtitle, back_region, help_region)
    draw_back_button(back_region)
    if help_region then
        draw_help_button(help_region)
    end
    local W = ui.W
    local left = back_region.x + back_region.w + 12
    local right = help_region and (help_region.x - 12) or (W - 22)
    local width = math.max(80, right - left)
    local title_x = left + math.floor(width / 2)
    gfx.text(title_x, back_region.y - 1, title, 32, true, G.INK, 1, width)
    if subtitle then
        gfx.text(title_x, back_region.y + 34, subtitle,
            17, false, G.MUTED, 1, width)
    end
end

local function draw_emblem(center_x, center_y, size)
    local half = math.floor(size / 2)
    gfx.rrect(center_x - half + 8, center_y + half - 24,
        size - 16, 24, 4, G.INK)
    gfx.rrect(center_x - half + 18, center_y + half - 46,
        size - 36, 24, 4, G.MUTED)
    gfx.rrect(center_x - half + 28, center_y + half - 68,
        size - 56, 24, 4, G.INK)
    gfx.line(center_x, center_y - half + 8, center_x,
        center_y + half - 66, 4, G.INK)
    gfx.line(center_x, center_y - half + 10, center_x + 24,
        center_y - half + 20, 4, G.INK)
    gfx.fill(center_x + 18, center_y - half + 18, 18, 12, G.INK)
    gfx.circle(center_x, center_y + half - 92, 6, G.INK)
end

local function draw_progress_bar(region, ratio, dark)
    local radius = math.floor(region.h / 2)
    gfx.rrect(region.x, region.y, region.w, region.h,
        radius, G.RULE)
    local width = math.floor(region.w * clamp(ratio, 0, 1))
    if width > 0 then
        gfx.rrect(region.x, region.y, math.max(region.h, width), region.h,
            radius, dark and G.INK or G.MUTED)
    end
end

local function draw_home_card(card)
    local region = card.box
    local tower = TOWERS[card.tower_id]
    local available = tower.available == true
    local fill = available and G.SURFACE or G.PAPER
    local border = available and G.INK or G.LINE
    local stroke = available and 3 or 2
    draw_panel(region, fill, border, 20, stroke)

    local badge_size = 58
    local badge = box(
        region.x + 18,
        region.y + 18,
        badge_size,
        badge_size
    )
    draw_panel(
        badge,
        available and G.INK or G.RULE,
        nil,
        14
    )
    gfx.text(
        badge.x + badge.w / 2,
        badge.y + math.floor((badge.h - 24) / 2),
        tower.ordinal,
        24,
        true,
        available and G.PAPER or G.MUTED,
        1
    )

    local text_x = badge.x + badge.w + 14
    local status_text = available
        and (
            tower.built_floors < tower.planned_floors
                and (tower.built_floors .. "层试玩")
                or (tower.built_floors .. "层")
        )
        or "后续开放"
    local floor_text = tostring(tower.planned_floors) .. " 层"

    if ui.landscape and card.tower_id == "copper" then
        gfx.text(text_x, region.y + 18,
            "当前开放 · " .. tower.built_floors .. " 层完整篇",
            20, true, G.MUTED, 0)
        gfx.text(region.x + 22, region.y + 78, tower.name,
            46, true, G.INK, 0)
        gfx.text(region.x + 24, region.y + 140, tower.tagline,
            27, true, G.MUTED, 0)
        draw_wrapped(
            tower.description,
            region.x + 24,
            region.y + 188,
            22,
            false,
            G.INK,
            region.w - 48,
            8,
            2
        )

        local tower_state = tower_state_for(card.tower_id)
        local completed = tower_state.completed == true
        local floor = clamp(tower_state.floor or 1, 1, tower.built_floors)
        local progress = floor / tower.built_floors
        local trial = tower.built_floors < tower.planned_floors
        local label_y = region.y + 306
        gfx.text(region.x + 24, label_y,
            trial and "试玩篇进度" or "古塔进度",
            20, true, G.MUTED, 0)
        gfx.text(region.x + region.w - 24, label_y,
            tostring(floor) .. " / " .. tower.built_floors .. " 层",
            23, true, G.INK, 2)
        local bar = box(
            region.x + 24,
            label_y + 38,
            region.w - 48,
            14
        )
        draw_progress_bar(bar, progress, true)
        gfx.text(
            region.x + 24,
            label_y + 72,
            completed and (trial and "已完成试玩篇，可重新挑战"
                or "已完成古塔，可重新挑战")
                or ("当前位于 " .. floor .. " 层 · "
                    .. tower_floor_title(card.tower_id, floor)),
            20,
            false,
            G.MUTED,
            0,
            region.w - 48
        )

        draw_wrapped(
            home_message,
            ui.home_note.x,
            ui.home_note.y,
            18,
            false,
            G.MUTED,
            ui.home_note.w,
            4,
            2
        )
        draw_panel(ui.home_help, G.PAPER, G.INK, 28, 2)
        gfx.text(
            ui.home_help.x + ui.home_help.w / 2,
            ui.home_help.y + 13,
            "玩法说明",
            22,
            true,
            G.INK,
            1
        )
        return
    end

    local tower_state = tower_state_for(card.tower_id)
    local completed = tower_state.completed == true
    local floor = clamp(tower_state.floor or 1, 1, tower.built_floors)
    gfx.text(text_x, region.y + 18, tower.name, 31, true, G.INK, 0,
        region.w - (text_x - region.x) - 100)
    gfx.text(region.x + region.w - 20, region.y + 20, floor_text,
        21, true, G.MUTED, 2)
    gfx.text(text_x, region.y + 59, tower.tagline .. " · " .. status_text,
        20, true, G.MUTED, 0,
        region.w - (text_x - region.x) - 22)
    draw_wrapped(
        tower.description,
        text_x,
        region.y + 92,
        18,
        false,
        G.INK,
        region.w - (text_x - region.x) - 24,
        4,
        2
    )
    local bar = box(
        text_x,
        region.y + region.h - 30,
        region.w - (text_x - region.x) - 130,
        10
    )
    draw_progress_bar(bar, floor / tower.built_floors, true)
    gfx.text(
        region.x + region.w - 20,
        region.y + region.h - 43,
        completed and "已通关 · 重走" or "进入登塔",
        20,
        true,
        G.INK,
        2
    )
end

local function draw_home()
    gfx.clear(G.PAPER)
    gfx.text(24, 18, "墨塔", 64, true, G.INK, 0)
    gfx.text(150, 54, "五重试炼 · 原创魔塔", 24, true, G.MUTED, 0)
    draw_emblem(ui.W - 72, 56, 92)
    gfx.text(ui.W - 126, 16, "五塔开放", 17, true, G.MUTED, 2)

    for index, card in ipairs(ui.home_cards) do
        draw_home_card(card)
    end

    if not ui.landscape then
        draw_panel(ui.home_help, G.SURFACE, G.INK, 20, 2)
        gfx.text(
            ui.home_help.x + ui.home_help.w / 2,
            ui.home_help.y + 17,
            "玩法说明",
            23,
            true,
            G.INK,
            1
        )
        draw_panel(ui.home_note, G.RULE, nil, 16)
        draw_wrapped(
            home_message,
            ui.home_note.x + 14,
            ui.home_note.y + 11,
            18,
            false,
            G.MUTED,
            ui.home_note.w - 28,
            3,
            2
        )
    end
end

local function draw_help()
    gfx.clear(G.PAPER)
    draw_page_header(
        "魔塔玩法",
        "保留经典规则 · 五座原创塔篇",
        ui.help_back,
        nil
    )
    for index, item in ipairs(HELP_ITEMS) do
        local region = ui.help_cards[index]
        draw_panel(region, G.SURFACE, G.LINE, 18, 2)
        local badge = box(region.x + 16, region.y + 16, 42, 42)
        gfx.rrect(badge.x, badge.y, badge.w, badge.h, 12, G.INK)
        gfx.text(
            badge.x + badge.w / 2,
            badge.y + 9,
            tostring(index),
            21,
            true,
            G.PAPER,
            1
        )
        gfx.text(region.x + 72, region.y + 17, item.title,
            27, true, G.INK, 0, region.w - 88)
        draw_wrapped(
            item.body,
            region.x + 20,
            region.y + 72,
            19,
            false,
            G.INK,
            region.w - 40,
            5,
            3
        )
    end
end

local function draw_stat_cards()
    local tower = active_state()
    local values = {
        tostring(tower.hero.hp),
        tostring(tower.hero.atk),
        tostring(tower.hero.def),
        tostring(tower.hero.gold),
    }
    local labels = {"生命", "攻击", "防御", "金币"}
    for index = 1, 4 do
        local region = ui.stats[index]
        draw_panel(region, G.SURFACE, G.LINE, 14, 1)
        gfx.text(
            region.x + region.w / 2,
            region.y + 6,
            labels[index],
            15,
            true,
            G.MUTED,
            1
        )
        local value_size = #values[index] >= 5 and 21 or 27
        gfx.text(
            region.x + region.w / 2,
            region.y + 31,
            values[index],
            value_size,
            true,
            G.INK,
            1,
            region.w - 8
        )
    end
end

local function draw_key_strip()
    local region = ui.keys
    local hero = active_state().hero
    gfx.rrect(region.x, region.y, region.w, region.h, 19, G.RULE)
    local labels = {
        "黄钥 " .. hero.keys.y,
        "蓝钥 " .. hero.keys.b,
        "红钥 " .. hero.keys.r,
    }
    if current_tower_id == "mirror" then
        labels[#labels + 1] = "潮印 " .. hero.seals
        labels[#labels + 1] = current_tide() == 1 and "潮位 高" or "潮位 低"
    elseif current_tower_id == "gear" then
        labels[#labels + 1] = gears_open() and "联动闸 开" or "联动闸 关"
    end
    local extra = (current_tower_id == "sundial"
        or current_tower_id == "oath") and 1 or 0
    local count = #labels + extra
    local part_width = region.w / count
    local font_size = count > 3 and 17 or 20
    if current_tower_id == "sundial" then
        local limit = math.floor(part_width) - 8
        local cost = sundial_breaker_cost(active_state().floor)
        local full = "晷火 " .. hero.ember .. "/" .. cost
        local compact = "晷火" .. hero.ember .. "/" .. cost
        if text_width(full, font_size, true) <= limit then
            labels[#labels + 1] = full
        elseif text_width(compact, font_size, true) <= limit then
            labels[#labels + 1] = compact
        else
            labels[#labels + 1] = "晷火 " .. hero.ember
        end
    elseif current_tower_id == "oath" then
        local limit = math.floor(part_width) - 8
        local sword = hero.sword_oaths
        local shield = hero.shield_oaths
        local full = "剑誓 " .. sword .. " 盾誓 " .. shield
        local mid = "剑" .. sword .. " 盾" .. shield
        local compact = "誓" .. sword .. "/" .. shield
        if text_width(full, font_size, true) <= limit then
            labels[#labels + 1] = full
        elseif text_width(mid, font_size, true) <= limit then
            labels[#labels + 1] = mid
        else
            labels[#labels + 1] = compact
        end
    end
    for index = 1, count do
        local center = region.x + math.floor(part_width * (index - 0.5))
        if index > 1 then
            gfx.line(
                region.x + math.floor(part_width * (index - 1)),
                region.y + 8,
                region.x + math.floor(part_width * (index - 1)),
                region.y + region.h - 8,
                2,
                G.LINE
            )
        end
        gfx.text(
            center,
            region.y + 5,
            labels[index],
            font_size,
            true,
            index == 1 and G.INK or G.MUTED,
            1,
            math.floor(part_width) - 8
        )
    end
end

local function draw_tile_label(x, y, size, content, font_size,
    fill, border, color, stroke)
    gfx.rrect(x + 4, y + 4, size - 8, size - 8,
        9, fill or G.SURFACE)
    if border then
        gfx.ring(x + 4, y + 4, size - 8, size - 8,
            9, stroke or 2, border)
    end
    gfx.text(
        x + size / 2,
        y + math.floor((size - font_size * 1.15) / 2),
        content,
        font_size,
        true,
        color or G.INK,
        1,
        size - 10
    )
end

local function draw_stairs(x, y, size, upward)
    gfx.rrect(x + 4, y + 4, size - 8, size - 8, 9, G.SURFACE)
    for step = 0, 3 do
        local step_y = y + size - 12 - step * 7
        local inset = 10 + step * 2
        gfx.line(x + inset + 11, step_y,
            x + size - inset, step_y, 3, G.INK)
    end
    if upward then
        draw_chevron(x + size / 2, y + 17, "up", 7, G.INK, 3)
    else
        draw_chevron(x + size / 2, y + 17, "down", 7, G.INK, 3)
    end
end

local MONSTER_BADGES = {
    Z = "王",
    X = "镜",
    Q = "主",
    z = "枢",
    v = "火",
    x = "昼",
    l = "誓",
    ["&"] = "约",
    ["!"] = "祭",
    ["+"] = "像",
    m = "永",
}

local function draw_monster_tile(x, y, size, symbol)
    gfx.rrect(x + 4, y + 4, size - 8, size - 8, 10, G.SURFACE)
    gfx.line(x + 13, y + 16, x + 18, y + 7, 3, G.INK)
    gfx.line(x + size - 13, y + 16, x + size - 18, y + 7, 3, G.INK)
    gfx.rrect(x + 10, y + 12, size - 20, size - 23, 10, G.INK)
    gfx.circle(x + 19, y + 25, 4, G.PAPER)
    gfx.circle(x + size - 19, y + 25, 4, G.PAPER)
    gfx.fill(x + 17, y + 24, 4, 4, G.MUTED)
    gfx.fill(x + size - 21, y + 24, 4, 4, G.MUTED)
    gfx.line(x + 20, y + 34, x + size - 20, y + 34, 3, G.MUTED)
    local badge_x = x + size - 12
    local badge_y = y + size - 12
    gfx.circle(badge_x, badge_y, 10, G.PAPER)
    gfx.circle(badge_x, badge_y, 10, G.INK)
    gfx.circle(badge_x, badge_y, 7, G.PAPER)
    local badge_label = MONSTER_BADGES[symbol] or symbol
    gfx.text(
        badge_x,
        badge_y - 9,
        badge_label,
        MONSTER_BADGES[symbol] and 14 or 15,
        true,
        G.INK,
        1
    )
end

local function draw_tile(x, y, size, symbol)
    if symbol == "#" then
        gfx.rrect(x, y, size, size, 5, G.MUTED)
        gfx.line(x + 9, y + 18, x + size - 9, y + 18, 2, G.PAPER)
        gfx.line(x + 9, y + 36, x + size - 9, y + 36, 2, G.PAPER)
        gfx.line(x + size / 2, y + 4, x + size / 2, y + 18, 2, G.RULE)
        gfx.line(x + 14, y + 18, x + 14, y + 36, 2, G.RULE)
        gfx.line(x + size - 14, y + 36, x + size - 14, y + size - 4,
            2, G.RULE)
        return
    end

    gfx.rrect(x, y, size, size, 6, G.PAPER)
    gfx.ring(x, y, size, size, 6, 1, G.RULE)

    if symbol == "." then
        gfx.circle(x + size / 2, y + size / 2, 2, G.RULE)
    elseif symbol == "<" or symbol == ">" then
        draw_stairs(x, y, size, symbol == ">")
    elseif symbol == "Y" then
        draw_tile_label(x, y, size, "黄门", 18, G.INK, nil, G.PAPER)
        gfx.circle(x + size / 2, y + size - 15, 3, G.PAPER)
    elseif symbol == "B" then
        draw_tile_label(x, y, size, "蓝门", 18, G.MUTED, nil, G.PAPER)
        gfx.circle(x + size / 2, y + size - 15, 3, G.PAPER)
    elseif symbol == "R" then
        draw_tile_label(x, y, size, "红门", 18, G.PAPER, G.INK, G.INK, 3)
        gfx.circle(x + size / 2, y + size - 15, 3, G.INK)
    elseif symbol == "y" then
        draw_tile_label(x, y, size, "黄钥", 17, G.INK, nil, G.PAPER)
    elseif symbol == "b" then
        draw_tile_label(x, y, size, "蓝钥", 17, G.MUTED, nil, G.PAPER)
    elseif symbol == "r" then
        draw_tile_label(x, y, size, "红钥", 17, G.PAPER, G.INK, G.INK, 3)
    elseif symbol == "a" then
        draw_tile_label(x, y, size, "攻+2", 15, G.INK, nil, G.PAPER)
    elseif symbol == "d" then
        draw_tile_label(x, y, size, "防+2", 15, G.SURFACE, G.INK, G.INK, 2)
    elseif symbol == "h" then
        draw_tile_label(x, y, size, "血300", 14, G.SURFACE, G.LINE, G.INK, 1)
    elseif symbol == "W" then
        draw_tile_label(x, y, size, "潮印", 16, G.INK, nil, G.PAPER)
    elseif symbol == "f" then
        draw_tile_label(x, y, size, "火种", 16, G.INK, nil, G.PAPER)
    elseif symbol == "e" then
        draw_tile_label(x, y, size, "结界", 16, G.SURFACE, G.INK, G.INK, 3)
    elseif symbol == "i" then
        draw_tile_label(x, y, size, "誓碑", 16, G.INK, nil, G.PAPER)
    elseif symbol == "j" then
        if active_state().hero.sword_oaths > 0 then
            draw_tile_label(x, y, size, "剑门", 16, G.PAPER, G.INK, G.INK, 3)
        else
            draw_tile_label(x, y, size, "剑门", 16, G.INK, nil, G.PAPER)
        end
    elseif symbol == "n" then
        if active_state().hero.shield_oaths > 0 then
            draw_tile_label(x, y, size, "盾门", 16, G.PAPER, G.INK, G.INK, 3)
        else
            draw_tile_label(x, y, size, "盾门", 16, G.INK, nil, G.PAPER)
        end
    elseif symbol == "I" then
        draw_tile_label(x, y, size, "镜门", 17, G.SURFACE, G.INK, G.INK, 3)
    elseif symbol == "T" then
        draw_tile_label(x, y, size, "潮眼", 16, G.SURFACE, G.LINE, G.INK, 2)
    elseif symbol == "~" then
        if current_tide() == 1 then
            draw_tile_label(x, y, size, "镜桥", 16, G.MUTED, nil, G.PAPER)
        else
            draw_tile_label(x, y, size, "镜桥", 16, G.PAPER, G.LINE, G.MUTED, 2)
        end
    elseif symbol == "_" then
        if current_tide() == 0 then
            draw_tile_label(x, y, size, "浅滩", 16, G.SURFACE, G.LINE, G.INK, 2)
        else
            draw_tile_label(x, y, size, "浅滩", 16, G.PAPER, G.LINE, G.MUTED, 2)
        end
    elseif symbol == "c" then
        draw_tile_label(x, y, size, "机箱", 16, G.SURFACE, G.INK, G.INK, 3)
    elseif symbol == "q" then
        draw_tile_label(x, y, size, "压箱", 15, G.INK, nil, G.PAPER)
    elseif symbol == "p" then
        draw_tile_label(x, y, size, "压板", 15, G.SURFACE, G.LINE, G.INK, 2)
    elseif symbol == "k" then
        if gears_open() then
            draw_tile_label(x, y, size, "闸门", 16, G.PAPER, G.INK, G.INK, 3)
        else
            draw_tile_label(x, y, size, "闸门", 16, G.INK, nil, G.PAPER)
        end
    elseif symbol == "g" then
        local economy = economy_for_floor(active_state().floor)
        draw_tile_label(x, y, size, "金" .. economy.small_gold,
            14, G.SURFACE, G.LINE, G.INK, 1)
    elseif symbol == "G" then
        local economy = economy_for_floor(active_state().floor)
        draw_tile_label(x, y, size, "金" .. economy.large_gold,
            14, G.INK, nil, G.PAPER)
    elseif symbol == "S" then
        gfx.rrect(x + 4, y + 4, size - 8, size - 8, 9, G.SURFACE)
        for stripe = 0, 3 do
            if stripe % 2 == 0 then
                gfx.fill(x + 8 + stripe * 10, y + 8, 10, 12, G.INK)
            end
        end
        gfx.text(x + size / 2, y + 22, "行商", 17, true, G.INK, 1)
    elseif ENEMIES[symbol] then
        draw_monster_tile(x, y, size, symbol)
    end
end

local function draw_hero(x, y, size)
    gfx.fill(x + 10, y + size - 8, size - 20, 4, G.LINE)
    gfx.rrect(x + 13, y + 20, size - 26, size - 22, 9, G.INK)
    gfx.circle(x + size / 2, y + 20, 11, G.INK)
    gfx.circle(x + size / 2, y + 21, 6, G.PAPER)
    gfx.fill(x + size / 2 - 5, y + 20, 3, 3, G.INK)
    gfx.fill(x + size / 2 + 3, y + 20, 3, 3, G.INK)
    gfx.line(x + 17, y + 29, x + size - 17, y + 29, 3, G.MUTED)
end

local function draw_board()
    local board = ui.board
    gfx.rrect(board.x - 6, board.y - 6, board.w + 12, board.h + 12,
        12, G.RULE)
    for row = 0, GRID_HEIGHT - 1 do
        for column = 0, GRID_WIDTH - 1 do
            local index = row * GRID_WIDTH + column + 1
            local x = board.x + column * (CELL_SIZE + CELL_GAP)
            local y = board.y + row * (CELL_SIZE + CELL_GAP)
            draw_tile(x, y, CELL_SIZE, current_cells[index] or "#")
        end
    end
    local player_row, player_column = position_of(current_pos)
    local player_x = board.x + (player_column - 1) * (CELL_SIZE + CELL_GAP)
    local player_y = board.y + (player_row - 1) * (CELL_SIZE + CELL_GAP)
    draw_hero(player_x, player_y, CELL_SIZE)

    if selected_index and selected_index >= 1
        and selected_index <= CELL_COUNT then
        local selected_row, selected_column = position_of(selected_index)
        local selected_x = board.x
            + (selected_column - 1) * (CELL_SIZE + CELL_GAP)
        local selected_y = board.y
            + (selected_row - 1) * (CELL_SIZE + CELL_GAP)
        gfx.ring(selected_x + 1, selected_y + 1,
            CELL_SIZE - 2, CELL_SIZE - 2, 7, 3, G.INK)
    end
end

local function draw_inspector()
    local region = ui.inspector
    draw_panel(region, G.SURFACE, G.LINE, 16, 2)
    local title, detail, badge = tile_summary(selected_index)
    local badge_width = badge ~= "" and 176 or 0
    gfx.text(
        region.x + 14,
        region.y + 7,
        title,
        23,
        true,
        G.INK,
        0,
        region.w - 28 - badge_width
    )
    if badge ~= "" then
        gfx.text(
            region.x + region.w - 14,
            region.y + 8,
            badge,
            20,
            true,
            badge == "无法战胜" and G.INK or G.MUTED,
            2,
            168
        )
    end
    gfx.text(
        region.x + 14,
        region.y + 38,
        detail,
        17,
        false,
        G.MUTED,
        0,
        region.w - 28
    )
    gfx.line(
        region.x + 14,
        region.y + 66,
        region.x + region.w - 14,
        region.y + 66,
        1,
        G.LINE
    )
    gfx.text(
        region.x + 14,
        region.y + 72,
        message_text,
        18,
        false,
        G.INK,
        0,
        region.w - 28
    )
end

local function draw_direction_button(region, direction, primary)
    local side = math.min(region.w, region.h)
    draw_panel(
        region,
        primary and G.RULE or G.SURFACE,
        G.LINE,
        20,
        2
    )
    draw_chevron(
        region.x + region.w / 2,
        region.y + region.h / 2,
        direction,
        math.floor(side * 0.24),
        G.INK,
        5
    )
end

local function draw_controls()
    draw_direction_button(ui.up, "up", false)
    draw_direction_button(ui.left, "left", false)
    draw_direction_button(ui.right, "right", false)
    draw_direction_button(ui.down, "down", false)
    draw_panel(ui.center, G.RULE, nil, 20)
    gfx.text(
        ui.center.x + ui.center.w / 2,
        ui.center.y + math.floor((ui.center.h - 25) / 2),
        "走",
        22,
        true,
        G.MUTED,
        1
    )

    local can_undo = #undo_stack > 0
    draw_panel(
        ui.undo,
        can_undo and G.INK or G.PAPER,
        can_undo and nil or G.LINE,
        math.floor(math.min(22, ui.undo.h * 0.35)),
        2
    )
    local compact_undo = ui.undo.h < 70
    local title_size = compact_undo and 21 or 25
    local title_y = compact_undo and 7 or 12
    local sub_size = compact_undo and 14 or 15
    local sub_y = compact_undo and 33 or 44
    gfx.text(
        ui.undo.x + ui.undo.w / 2,
        ui.undo.y + title_y,
        "撤销一步",
        title_size,
        true,
        can_undo and G.PAPER or G.MUTED,
        1
    )
    gfx.text(
        ui.undo.x + ui.undo.w / 2,
        ui.undo.y + sub_y,
        can_undo and ("可退回 " .. #undo_stack .. " 步") or "暂无可撤销步骤",
        sub_size,
        false,
        can_undo and G.RULE or G.MUTED,
        1,
        ui.undo.w - 16
    )

    local caption = ui.undo_caption
    gfx.text(
        caption.x + caption.w / 2,
        caption.y + 4,
        "进度已自动保存",
        17,
        true,
        G.MUTED,
        1,
        caption.w
    )
    gfx.text(
        caption.x + caption.w / 2,
        caption.y + 29,
        "最多可撤销 10 步",
        16,
        false,
        G.MUTED,
        1,
        caption.w
    )
end

local function draw_game()
    local tower = active_state()
    local info = current_tower_info()
    local trial = info.built_floors < info.planned_floors
    gfx.clear(G.PAPER)
    draw_page_header(
        tower.floor .. "F · " .. tower_floor_title(current_tower_id, tower.floor),
        info.name .. " · " .. info.built_floors
            .. (trial and " 层试玩篇" or " 层完整篇"),
        ui.back,
        ui.help
    )
    draw_stat_cards()
    draw_key_strip()
    draw_board()
    draw_inspector()
    draw_controls()
end

local function draw_shop_overlay()
    local region = ui.shop_box
    local tower = active_state()
    local hero = tower.hero
    local economy = economy_for_floor(tower.floor)
    draw_panel(region, G.PAPER, G.INK, 26, 3)
    gfx.text(region.x + 30, region.y + 24, "行商", 38, true, G.INK, 0)
    gfx.text(
        region.x + region.w - 30,
        region.y + 28,
        "金币 " .. hero.gold,
        25,
        true,
        G.INK,
        2
    )
    gfx.text(
        region.x + 30,
        region.y + 78,
        "选择一项永久强化，离开后仍可回来",
        20,
        false,
        G.MUTED,
        0,
        region.w - 60
    )
    local options = {
        {
            kind = "atk",
            title = "磨砺 · 攻击 +2",
            sub = "当前攻击 " .. hero.atk,
        },
        {
            kind = "def",
            title = "铸甲 · 防御 +2",
            sub = "当前防御 " .. hero.def,
        },
        {
            kind = "hp",
            title = "热汤 · 生命 +" .. economy.hp_gain,
            sub = "当前生命 " .. hero.hp,
        },
    }
    for index, option in ipairs(options) do
        local option_region = ui.shop_options[index]
        local cost = shop_cost(economy, option.kind)
        local affordable = hero.gold >= cost
        draw_panel(
            option_region,
            affordable and G.SURFACE or G.RULE,
            affordable and G.INK or G.LINE,
            18,
            2
        )
        gfx.text(
            option_region.x + 18,
            option_region.y + 10,
            option.title,
            25,
            true,
            affordable and G.INK or G.MUTED,
            0,
            option_region.w - 116
        )
        gfx.text(
            option_region.x + 18,
            option_region.y + 44,
            option.sub,
            17,
            false,
            G.MUTED,
            0,
            option_region.w - 116
        )
        gfx.text(
            option_region.x + option_region.w - 18,
            option_region.y + 19,
            tostring(cost) .. " 金",
            24,
            true,
            affordable and G.INK or G.MUTED,
            2
        )
    end
    if shop_message ~= "" then
        gfx.text(
            region.x + 30,
            region.y + region.h - 122,
            shop_message,
            19,
            true,
            G.MUTED,
            0,
            region.w - 60
        )
    end
    draw_panel(ui.shop_close, G.INK, nil, 22)
    gfx.text(
        ui.shop_close.x + ui.shop_close.w / 2,
        ui.shop_close.y + 12,
        "离开行商",
        23,
        true,
        G.PAPER,
        1
    )
end

local function draw_oath_overlay()
    local region = ui.oath_box
    local hero = active_state().hero
    draw_panel(region, G.PAPER, G.INK, 26, 3)
    gfx.text(region.x + 28, region.y + 22, "双誓殿", 36, true, G.INK, 0)
    gfx.text(
        region.x + region.w - 28,
        region.y + 26,
        "剑誓 " .. hero.sword_oaths .. "  盾誓 " .. hero.shield_oaths,
        20,
        true,
        G.INK,
        2,
        region.w - 190
    )
    gfx.text(
        region.x + 28,
        region.y + 72,
        "选择一项永久誓约，祭坛只可立誓一次",
        19,
        false,
        G.MUTED,
        0,
        region.w - 56
    )
    local options = {
        {
            title = "剑誓 · 攻击 +5",
            sub = "当前攻击 " .. hero.atk,
        },
        {
            title = "盾誓 · 防御 +5",
            sub = "当前防御 " .. hero.def,
        },
    }
    for index, option in ipairs(options) do
        local option_region = ui.oath_options[index]
        draw_panel(option_region, G.SURFACE, G.INK, 18, 2)
        gfx.text(
            option_region.x + 18,
            option_region.y + 12,
            option.title,
            25,
            true,
            G.INK,
            0,
            option_region.w - 36
        )
        gfx.text(
            option_region.x + 18,
            option_region.y + 46,
            option.sub,
            18,
            false,
            G.MUTED,
            0,
            option_region.w - 36
        )
    end
    draw_panel(ui.oath_close, G.INK, nil, 22)
    gfx.text(
        ui.oath_close.x + ui.oath_close.w / 2,
        ui.oath_close.y + 12,
        "暂不立誓",
        22,
        true,
        G.PAPER,
        1
    )
end

local function draw_complete_overlay()
    local region = ui.complete_box
    local tower = active_state()
    local hero = tower.hero
    local info = current_tower_info()
    draw_panel(region, G.PAPER, G.INK, 28, 3)
    gfx.text(
        region.x + region.w / 2,
        region.y + 28,
        info.completion_title,
        44,
        true,
        G.INK,
        1
    )
    gfx.text(
        region.x + region.w / 2,
        region.y + 88,
        info.completion_subtitle,
        25,
        true,
        G.MUTED,
        1
    )
    gfx.line(
        region.x + 30,
        region.y + 132,
        region.x + region.w - 30,
        region.y + 132,
        2,
        G.LINE
    )
    gfx.text(
        region.x + region.w / 2,
        region.y + 156,
        info.completion_line,
        22,
        false,
        G.INK,
        1,
        region.w - 50
    )
    draw_wrapped(
        info.completion_body,
        region.x + 34,
        region.y + 202,
        20,
        false,
        G.MUTED,
        region.w - 68,
        7,
        4
    )

    local stat_y = region.y + 330
    local stat_gap = 10
    local stat_w = math.floor((region.w - 68 - stat_gap * 3) / 4)
    local stats = {
        {"生命", hero.hp},
        {"攻击", hero.atk},
        {"防御", hero.def},
        {"金币", hero.gold},
    }
    for index, stat in ipairs(stats) do
        local stat_region = box(
            region.x + 34 + (index - 1) * (stat_w + stat_gap),
            stat_y,
            stat_w,
            84
        )
        draw_panel(stat_region, G.SURFACE, G.LINE, 14, 1)
        gfx.text(
            stat_region.x + stat_region.w / 2,
            stat_region.y + 8,
            stat[1],
            16,
            true,
            G.MUTED,
            1
        )
        gfx.text(
            stat_region.x + stat_region.w / 2,
            stat_region.y + 37,
            tostring(stat[2]),
            25,
            true,
            G.INK,
            1,
            stat_region.w - 10
        )
    end
    gfx.text(
        region.x + region.w / 2,
        stat_y + 104,
        "行走 " .. tower.steps .. " 步 · 进度已自动保存",
        19,
        false,
        G.MUTED,
        1
    )

    draw_panel(ui.complete_home, G.SURFACE, G.INK, 21, 2)
    gfx.text(
        ui.complete_home.x + ui.complete_home.w / 2,
        ui.complete_home.y + 16,
        "返回选塔",
        24,
        true,
        G.INK,
        1
    )
    draw_panel(ui.complete_restart, G.INK, nil, 21)
    gfx.text(
        ui.complete_restart.x + ui.complete_restart.w / 2,
        ui.complete_restart.y + 16,
        "重新挑战",
        24,
        true,
        G.PAPER,
        1
    )
end

local function draw_reset_confirm()
    local region = ui.confirm_box
    local info = current_tower_info()
    draw_panel(region, G.PAPER, G.INK, 26, 3)
    gfx.text(
        region.x + region.w / 2,
        region.y + 30,
        "重新挑战《" .. info.name .. "》？",
        31,
        true,
        G.INK,
        1,
        region.w - 44
    )
    draw_wrapped(
        "这会清空当前生命、属性、钥匙、楼层与全部已走进度，不能撤销。",
        region.x + 34,
        region.y + 96,
        21,
        false,
        G.MUTED,
        region.w - 68,
        7,
        3
    )
    draw_panel(ui.confirm_cancel, G.SURFACE, G.LINE, 20, 2)
    gfx.text(
        ui.confirm_cancel.x + ui.confirm_cancel.w / 2,
        ui.confirm_cancel.y + 15,
        "取消",
        23,
        true,
        G.INK,
        1
    )
    draw_panel(ui.confirm_reset, G.INK, nil, 20)
    gfx.text(
        ui.confirm_reset.x + ui.confirm_reset.w / 2,
        ui.confirm_reset.y + 15,
        "重新开始",
        23,
        true,
        G.PAPER,
        1
    )
end

local function draw_current()
    layout()
    if screen == "home" then
        draw_home()
    elseif screen == "help" then
        draw_help()
    else
        draw_game()
        if overlay == "shop" then
            draw_shop_overlay()
        elseif overlay == "oath" then
            draw_oath_overlay()
        elseif overlay == "complete" then
            draw_complete_overlay()
        elseif overlay == "reset_confirm" then
            draw_reset_confirm()
        end
    end
end

local function flush_rect(mode, region)
    local x = clamp(math.floor(region.x), 0, ui.W)
    local y = clamp(math.floor(region.y), 0, ui.H)
    local right = clamp(math.ceil(region.x + region.w), 0, ui.W)
    local bottom = clamp(math.ceil(region.y + region.h), 0, ui.H)
    local width = right - x
    local height = bottom - y
    if width > 0 and height > 0 then
        gfx.flush(mode, x, y, width, height)
    end
end

local function refresh_page()
    draw_current()
    gfx.flush("page")
end

local function refresh_modal()
    draw_current()
    if overlay == "shop" and ui.shop_box then
        flush_rect("fast", box(
            ui.shop_box.x - 4,
            ui.shop_box.y - 4,
            ui.shop_box.w + 8,
            ui.shop_box.h + 8
        ))
    elseif overlay == "oath" and ui.oath_box then
        flush_rect("fast", box(
            ui.oath_box.x - 4,
            ui.oath_box.y - 4,
            ui.oath_box.w + 8,
            ui.oath_box.h + 8
        ))
    elseif overlay == "complete" and ui.complete_box then
        flush_rect("fast", box(
            ui.complete_box.x - 4,
            ui.complete_box.y - 4,
            ui.complete_box.w + 8,
            ui.complete_box.h + 8
        ))
    elseif overlay == "reset_confirm" and ui.confirm_box then
        flush_rect("fast", box(
            ui.confirm_box.x - 4,
            ui.confirm_box.y - 4,
            ui.confirm_box.w + 8,
            ui.confirm_box.h + 8
        ))
    else
        gfx.flush("page")
    end
end

local function refresh_game_result(result)
    if result == "none" then
        return
    end
    if result == "page" then
        update_keys()
        refresh_page()
        return
    end
    update_keys()
    draw_current()
    if result == "move" and action_counter > 0
        and action_counter % FULL_REFRESH_STEPS == 0 then
        gfx.flush("full")
        return
    end
    flush_rect("fast", ui.board_region)
    if result == "move" then
        flush_rect("fast", ui.hud_region)
        flush_rect("fast", ui.inspector_region)
    else
        flush_rect("fast", ui.inspector_region)
    end
end

local function board_index_at(x, y)
    local board = ui.board
    if not contains(board, x, y) then
        return nil
    end
    local column = math.floor((x - board.x) / (CELL_SIZE + CELL_GAP)) + 1
    local row = math.floor((y - board.y) / (CELL_SIZE + CELL_GAP)) + 1
    column = clamp(column, 1, GRID_WIDTH)
    row = clamp(row, 1, GRID_HEIGHT)
    return index_of(row, column)
end

local function hit_at(x, y)
    if screen == "home" then
        if contains(ui.home_help, x, y) then
            return "home_help"
        end
        for _, card in ipairs(ui.home_cards) do
            if contains(card.box, x, y) then
                return "tower:" .. card.tower_id
            end
        end
        return nil
    end

    if screen == "help" then
        if contains(ui.help_back, x, y) then
            return "help_back"
        end
        return nil
    end

    if overlay == "shop" then
        for index, region in ipairs(ui.shop_options) do
            if contains(region, x, y) then
                return "shop_option:" .. index
            end
        end
        if contains(ui.shop_close, x, y) then
            return "shop_close"
        end
        return nil
    end

    if overlay == "oath" then
        for index, region in ipairs(ui.oath_options or {}) do
            if contains(region, x, y) then
                return "oath_option:" .. index
            end
        end
        if ui.oath_close and contains(ui.oath_close, x, y) then
            return "oath_close"
        end
        return nil
    end

    if overlay == "complete" then
        if contains(ui.complete_home, x, y) then
            return "complete_home"
        end
        if contains(ui.complete_restart, x, y) then
            return "complete_restart"
        end
        return nil
    end

    if overlay == "reset_confirm" then
        if contains(ui.confirm_cancel, x, y) then
            return "confirm_cancel"
        end
        if contains(ui.confirm_reset, x, y) then
            return "confirm_reset"
        end
        return nil
    end

    if contains(ui.back, x, y) then
        return "game_back"
    end
    if contains(ui.help, x, y) then
        return "game_help"
    end
    if contains(ui.undo, x, y) then
        return "undo"
    end
    if contains(ui.up, x, y) then
        return "move_up"
    elseif contains(ui.down, x, y) then
        return "move_down"
    elseif contains(ui.left, x, y) then
        return "move_left"
    elseif contains(ui.right, x, y) then
        return "move_right"
    end
    local tile_index = board_index_at(x, y)
    if tile_index then
        return "tile:" .. tile_index
    end
    return nil
end

local function move_direction(direction)
    if screen ~= "game" or overlay then
        return
    end
    refresh_game_result(attempt_move(direction))
end

local function return_home()
    if screen == "game" then
        persist_current_floor()
    end
    overlay = nil
    oath_tile_index = nil
    screen = "home"
    local tower = active_state()
    local info = current_tower_info()
    if tower and tower.completed then
        home_message = "《" .. info.name .. "》已通关，可点击古塔重新挑战"
    elseif tower then
        home_message = "《" .. info.name .. "》当前进度："
            .. tostring(tower.floor) .. " / "
            .. tostring(info.built_floors) .. " 层"
    end
    save_state()
    update_keys()
    refresh_page()
end

local function open_help()
    screen_before_help = screen
    overlay = nil
    screen = "help"
    update_keys()
    refresh_page()
end

local function close_help()
    if screen_before_help == "game" then
        screen = "game"
    else
        screen = "home"
    end
    update_keys()
    refresh_page()
end

local function activate_hit(id)
    if not id then
        return
    end
    if id == "home_help" then
        open_help()
        return
    end
    if id == "help_back" then
        close_help()
        return
    end
    if id:sub(1, 6) == "tower:" then
        local tower_id = id:sub(7)
        local tower = TOWERS[tower_id]
        if tower and tower.available then
            if open_tower(tower_id) then
                update_keys()
                refresh_page()
            end
        else
            home_message = tower
                and ("《" .. tower.name .. "》将在后续阶段开放")
                or "这座塔暂未开放"
            draw_current()
            if ui.landscape and ui.home_featured then
                flush_rect("fast", ui.home_featured)
            else
                flush_rect("fast", ui.home_note)
            end
        end
        return
    end
    if id == "game_back" then
        return_home()
        return
    end
    if id == "game_help" then
        screen_before_help = "game"
        overlay = nil
        screen = "help"
        update_keys()
        refresh_page()
        return
    end
    if id == "undo" then
        if undo_action() then
            update_keys()
            refresh_page()
        else
            draw_current()
            flush_rect("fast", ui.inspector_region)
        end
        return
    end
    if id == "move_up" or id == "move_down"
        or id == "move_left" or id == "move_right" then
        move_direction(id:sub(6))
        return
    end
    if id:sub(1, 5) == "tile:" then
        local tile_index = tonumber(id:sub(6))
        if tile_index and screen == "game" and not overlay then
            selected_index = clamp(tile_index, 1, CELL_COUNT)
            draw_current()
            flush_rect("fast", ui.board_region)
            flush_rect("fast", ui.inspector_region)
        end
        return
    end
    if id:sub(1, 12) == "shop_option:" then
        local option_index = tonumber(id:sub(13))
        local kinds = {"atk", "def", "hp"}
        if option_index and kinds[option_index] then
            buy_shop_item(kinds[option_index])
            update_keys()
            refresh_modal()
        end
        return
    end
    if id == "shop_close" then
        close_shop()
        update_keys()
        refresh_page()
        return
    end
    if id:sub(1, 12) == "oath_option:" then
        local option_index = tonumber(id:sub(13))
        local kind = option_index == 1 and "sword"
            or (option_index == 2 and "shield" or nil)
        if kind and choose_oath(kind) then
            update_keys()
            refresh_page()
        elseif overlay == "oath" then
            refresh_modal()
        end
        return
    end
    if id == "oath_close" then
        close_oath()
        update_keys()
        refresh_page()
        return
    end
    if id == "complete_home" then
        return_home()
        return
    end
    if id == "complete_restart" then
        overlay = "reset_confirm"
        update_keys()
        refresh_page()
        return
    end
    if id == "confirm_cancel" then
        overlay = "complete"
        update_keys()
        refresh_page()
        return
    end
    if id == "confirm_reset" then
        reset_active_tower()
        update_keys()
        refresh_page()
    end
end

local function gesture_fallback(direction, now)
    if screen ~= "game" or overlay then
        return
    end
    if now - last_raw_gesture_ms < 120
        or now - last_fallback_gesture_ms < 120 then
        return
    end
    last_fallback_gesture_ms = now
    move_direction(direction)
end

local function gesture_raw(direction)
    if screen ~= "game" or overlay then
        return
    end
    local now = current_ms()
    if now - last_fallback_gesture_ms < 120
        or now - last_raw_gesture_ms < 120 then
        return
    end
    last_raw_gesture_ms = now
    move_direction(direction)
end

local function handle_physical_left()
    if screen == "home" then
        open_help()
    elseif screen == "help" then
        if screen_before_help == "game" then
            screen = "game"
            update_keys()
            refresh_page()
        else
            close_help()
        end
    elseif overlay == "shop" then
        close_shop()
        update_keys()
        refresh_page()
    elseif overlay == "oath" then
        close_oath()
        update_keys()
        refresh_page()
    elseif overlay == "complete" then
        return_home()
    elseif overlay == "reset_confirm" then
        overlay = "complete"
        update_keys()
        refresh_page()
    else
        return_home()
    end
end

local function handle_physical_right()
    if screen == "home" then
        sys.exit()
    elseif screen == "help" then
        if screen_before_help == "game" then
            screen = "game"
            update_keys()
            refresh_page()
        else
            close_help()
        end
    elseif overlay == "complete" then
        overlay = "reset_confirm"
        update_keys()
        refresh_page()
    elseif overlay == "reset_confirm" then
        reset_active_tower()
        update_keys()
        refresh_page()
    elseif screen == "game" and not overlay then
        screen_before_help = "game"
        overlay = nil
        screen = "help"
        update_keys()
        refresh_page()
    end
end

function on_init()
    load_state()
    current_tower_id = "copper"
    screen = "home"
    overlay = nil
    undo_stack = {}
    screen_before_help = "home"
    layout()
    update_keys()
end

function on_draw()
    draw_current()
end

function on_touch(ev, x, y)
    layout()
    if ev == "down" then
        local id = hit_at(x, y)
        press_id = id
        local can_swipe = screen == "game" and not overlay
            and (id == nil or id:sub(1, 5) == "tile:")
        touch_start = {
            x = x,
            y = y,
            can_swipe = can_swipe,
        }
        return
    end
    if ev == "move" then
        return
    end
    if ev ~= "up" then
        return
    end

    local start = touch_start
    touch_start = nil
    local pressed = press_id
    press_id = nil

    if start and start.can_swipe then
        local dx = x - start.x
        local dy = y - start.y
        local threshold = 28
        if math.abs(dx) >= threshold or math.abs(dy) >= threshold then
            local direction
            if math.abs(dx) > math.abs(dy) then
                direction = dx > 0 and "right" or "left"
            else
                direction = dy > 0 and "down" or "up"
            end
            gesture_fallback(direction, current_ms())
            return
        end
    end

    if pressed and hit_at(x, y) == pressed then
        activate_hit(pressed)
    end
end

function on_swipe(dir)
    if type(dir) ~= "number" then
        return
    end
    gesture_raw(dir < 0 and "right" or "left")
end

function on_vswipe(dir)
    if type(dir) ~= "number" then
        return
    end
    gesture_raw(dir < 0 and "up" or "down")
end

function on_key(key)
    layout()
    local left_key, right_key = 0, 2
    if ui.landscape then
        left_key, right_key = 2, 0
    end
    if key == left_key then
        handle_physical_left()
    elseif key == right_key then
        handle_physical_right()
    end
end

function on_wake()
    draw_current()
    gfx.flush("page")
end

function on_exit()
    if screen == "game" then
        persist_current_floor()
    end
    save_state()
    if sys.drag_mode then
        pcall(sys.drag_mode, false)
    end
end




