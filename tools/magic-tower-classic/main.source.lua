local SAVE_FILE = "save.json"
local SAVE_VERSION = 1
local SETTINGS_FILE = "settings.json"
local SETTINGS_VERSION = 1
local GRID = 11
local CELL_COUNT = 121
local LAST_FLOOR = 26
local CELL = 58
local GAP = 2
local STRIDE = CELL + GAP
local BOARD_SIZE = GRID * STRIDE - GAP
local FULL_REFRESH_STEPS = 30
local HIDDEN_LIMIT_MS = 3600000
local G = gfx.G

local MAP_DATA = {
    "001020020020020013020020020020001001020020020020098020020020020001001020020020020000020020020020001001020020020020000020020020020001001020020020020000020020020020001001020020020020000020020020020001001001020020020000020020020001001001001001001001002001001001001001019001019001000024000001019001019019019019019019099019019019019019019019019019019000019019019019019",
    "013098006040041040000000000000000001001001001001001001001001001000011000044002000001011006011001000006044010001000001011006011001000001002001001000001001001043001000006045000001000002063040042001000009000007001000001001001001001000001002001001000000000000000000000000045000001001004001001001002001011012006001008097000001006046007011034006001000014000001006006006",
    "014001000055000001010009006008001097001009001012001010009006007001000001006001006001010009006054001000001006001006001001001001002001000001000001000000000002000000001000001002001001002001001002001001000005000000000000001000054000001000001002001001003001115001115001000001006001012011001000001000001098001006001012011001000001000001013001010001012011001026001027001",
    "071041006001023022021001001001001041006000001000000000001000042000006044000001001002001001000001000001002001001000044000001006001041000000000001001001000001006001042040001000042041042000001006001041040001001001001001000000000001000000000000000000001001002001001000001001001001042001041000041001000001000000000000001009042006001098014097001001001001010012006001013",
    "000043000001000025000001000043000002001002001000000000001002001002000001000001001115001001000001000000001044001048049048001044001000042001011001009048009001011001042042001011001001004001001011001042041001000001046047046001000001041000001000001010046010001000001000000001000001001003001001000001000098001000001006000006001000001097013001000043000000000043000001014",
    "036001011001012063000000063006007000001010001063000000000000063006048001000001045000001001002001001000002063001076045001000046045027048001000001001001001000000000045010001000000000042044000000000000009001001043001001001001000000000000026001043001000000000046047000001001001042001002001003001002001097000001000001042001009002098001014000042000000000001006001013001",
    "030056001009001006051039001012012056006001010001000006051001065012006049003000003049000006001000065000000001047001000000000001052000001001001004001001001001001002001000000064000006006006000064000000000001001001001001001001001001001000001048002048000000000000000001000001002001002001001001001003001000001048001000000001001000097001000000000001013098002002000014001",
    "013098000000000000000000001001001001001000049001003001056000001001001000049009001050001010056000001000000001001001015001001001000000000000003050115032015050003000000000001001001001015001001001001000000001011010001050001009011001000000001006011001003001011006001000000001001007007012007007001001000000000001001001004001001001000000001000000002014097000002000000001",
    "014001000000000000001000006056000097001000001001002001002001001000000001000001000000003000000001010000001000001060001001001048001043048001000001011001013098000001043049001009001011001001001001001000048001043001000000000001000049000000001043001001001047001002001001000001000056000001056001000000000000001001001002001000001001001000000000060000000001000051050051000",
    "035006000001001001000000000001000006000066002000000000001000002056001002001001000001001001000001006000000000001000001097000000001006000000000004000001014001000001011001003001001000001001001000001001009052010001060001013001000001011001002001001000000098002000001006056011056001001003001001000001006007056011001065060065001000002056073007056002012065012001000001000",
    "000001001009066001066010001001000000000001001002001002001001000052000000000000000001000000000052012000001000001001001001001000001001048001000000006006006000000001006049001000001001001001002001001006048001000115097014001000002049000000001001001001001001002001001000000001011009010001000049000001006098001011009010004060001060001006013001011009010001007001007001011",
    "011001006001007001008001012078012011001006001007001008001068069068011001006001007001008001000068000002001002001002001002001001003001000000000000000001000000000000000002001001003001001001003001001002009001000068012067012068000001010009001066001001001001001066001010009001066001023022021001066001010001001004001011000011001004001001014097000000000000000000000098013",
    "027009001000054055054000001012038010000001000001002001000001000012000000001000001055001000001000000000067001000001006001000001058000067061001000001006001000001057058001003001000001011001000001003001000000000000001011001000000000000001001001000001001001000001001001009067002068068069068068002067010001001001001001003001001001001001013098000000000000000000000097014",
    "000067000000000000000001000061000000001001001001001002001000001000000001000000068000000001000001000012001004001001001000001000001000054001000000061001068001010001000055001000062015001069001010001000054001061115026001068001010001009000001001001001001000001000001009000054000001000000000061000001009001001000001012001001001001001000014097000003098013001031062002000",
    "001000058036013098000000000000001001000012001001001001001012000001001000001001001001001001001000001001000001001001033001001001000001001000001001001115001001001000001001000011001001061001001011000001001000020020001062001020020000001001000020020001061001020020000001001000020020001003001020020000001001068069068003097003068069068001001001001001001014001001001001001",
    "000000000097014020013098000000000000020020020020020020020020020000000020020001001001001001020020000000020001001026001027001001020000000020001001009001009001001020000000020001001010001010001001020000000020020001000001000001020020000000020020001002001002001020020000000020020020000000000020020020000000020020020020004020020020020000000000000000000000000000000000000",
    "020020020020020097014020020020020020020020020020000020020020020020020020020020020000020020020020020020020020020001004001020020020020020020020001026119001001020020020020020020001001053001001020020020020020020001001098001001020020020020020020001001013001001020020020020020020020001001001020020020020020020020020020020020020020020020020020020020020020020020020020020",
    "020058062000000000000000000000058020062020020020020020020020020000020000020058000000000000000000058020000020000020020020020020020020020000020000020058000000000058020020000020058000000020020020000020020000020020020020020058000058020020062020020020014020000020020020020058062000070097020058000000058020020020020020020020020020020000013098070000000000000000000000058",
    "020020020020020020020020020020020020020020020020020020020020020020020020020020020020020020020020020020020020020001001001020020020020020020020001001028001001020020020020020020001001115001001020020020020020020001001004001001020020020020020020020001004001020020020020020020020020020020020020020020020020020020020020020020020020020020014097000000000000000000000098000",
    "000000000000000000000000000000000000020000020020020020020000020000000020000020020020020020000020000000020000020020013020020000020000000020000020020098020020000020000000020053020020000020020053020000000020115020020059020020115020000000020075020020129020020080020000000020020020020000020020020020000000020020020020000020020020020000000000000000000000000000000097014",
    "070010050011062008062011050010070012020006020007020007020006020012020009050000058000058000050009020011020006020000014000020006020011062007058000000097000000058007062008020000020000020000020000020008062007058000000098000000058007062011020006020000000000020006020011020009050000058000058000050009020012020006020007020007020006020012070010050011062008062011050010070",
    "020020020020020020020020020020020020020000000020059020000000020020020000000020020057020020000000020020000000000020057020000000000020020020000000000000000000000020020020020000000000097000000000020020020020020000000020000000020020020020020020020015014015020020020020020020020020020020020020020020020020020020020020020020020020020020020020020020020020020020020020020",
    "020020020020020014020020020020020020020020020020097020020020020020020020020020000000024020020020020015015015020020004020020015015015010010015020020039020020015009009013010058004039098039004058009013010010015020020039020020015009009015015015020020004020020015015015020020020015015058015015020020020020020020015012012012015020020020020020020015012013012015020020020",
    "058000000010010010000000020000012000020020020020020020000003000020010020020057058058058000020000020010020020030020020020020020000020000057020020020020020020039000020020004059115202020020039003097014000057020020020020020020039000020010020020030020020020020020000020010020020057058058058000020000020000020020020020020020000003000020058000000010010010000000020000012",
    "012020020020020014020020020020012000000000000000097000000000000000020003020020036003036020020003020000000000020020036020020000000000000020058020020020020020058020000000020058020020020020020058020000011020058020020005020020058020011011020057031020115020031057020011011020020020020059020020020020011000020020020057004057020020020000058000012012000020000012012000058",
    "012000020000000000009009009000058020000003000020020020020020020000020000020000058058058057020020009020000020020020020020030020020009020000039020020020020020020057000014097003039020020203115059004020020000039020020020020020020057000020000020020020020020030020020009020000020000058058058057020020009020000003000020020020020020020000012000020000000000009009009000058",
    "019019019015015015015015019019019019019019015181182183015019019019019019019015184185186015019019019019019019015187188189015019019019019019019015015000015015019019019019012012012012057012012012012019019019019019019058019019019019019019019019030058059058030019019019019019019019019058019019019019019019019019019012057012019019019019019019019019019097019019019019019",
}

local MONSTERS = {
    {50, 20, 1, 1, 1, "绿头怪", "slime"},
    {70, 15, 2, 2, 2, "红头怪", "slime"},
    {100, 20, 5, 3, 3, "小蝙蝠", "bat"},
    {200, 35, 10, 5, 5, "青头怪", "slime"},
    {110, 25, 5, 5, 4, "骷髅人", "bone"},
    {150, 40, 20, 8, 6, "骷髅士兵", "bone"},
    {300, 75, 45, 13, 10, "兽面人", "beast"},
    {450, 150, 90, 22, 19, "初级卫兵", "guard"},
    {150, 65, 30, 10, 8, "大蝙蝠", "bat"},
    {550, 160, 90, 25, 20, "红蝙蝠", "bat"},
    {1300, 300, 150, 40, 35, "白衣武士", "sword"},
    {700, 250, 125, 32, 30, "怪王", "king"},
    {500, 400, 260, 47, 45, "红衣法师", "mage"},
    {15000, 1000, 1000, 100, 100, "红衣魔王", "demon"},
    {850, 350, 200, 45, 40, "金甲卫士", "guard"},
    {900, 750, 650, 77, 70, "金甲队长", "guard"},
    {400, 90, 50, 15, 12, "骷髅队长", "bone"},
    {1500, 830, 730, 80, 70, "灵法师", "mage"},
    {1200, 980, 900, 88, 75, "灵武士", "guard"},
    {30000, 1700, 1500, 250, 220, "冥灵魔王", "demon"},
    {250, 120, 70, 20, 17, "麻衣法师", "mage"},
    {2000, 680, 590, 70, 65, "冥战士", "guard"},
    {2500, 900, 850, 84, 75, "冥队长", "guard"},
    {125, 50, 25, 10, 7, "初级法师", "mage"},
    {100, 200, 110, 30, 25, "高级法师", "mage"},
    {500, 115, 65, 15, 15, "石头怪人", "stone"},
    {900, 450, 330, 50, 50, "兽面武士", "beast"},
    {1200, 620, 520, 65, 75, "双手剑士", "sword"},
    {1250, 500, 400, 55, 55, "冥卫兵", "guard"},
    {1500, 560, 460, 60, 60, "高级卫兵", "guard"},
    {3100, 1150, 1050, 92, 80, "影子战士", "sword"},
    {99999, 5000, 4000, 0, 0, "血影", "shadow"},
    {99999, 9999, 5000, 0, 0, "魔龙", "dragon"},
}

local FAMILY_BADGE = {
    slime = "史", bat = "蝠", bone = "骷", beast = "兽",
    guard = "卫", mage = "法", king = "王", sword = "剑",
    stone = "石", demon = "魔", shadow = "影", dragon = "龙",
}

local STORY = {
    opening = "n|这是一个很古老的故事\n在很久很久以前，在遥远的西方大地上，有着这样一个王国，王国虽小但全国的人们都生活得非常幸福和快乐。|n|突然有一天，从天空飞来一群可怕的怪物，它们来到皇宫，抢走了国王唯一的女儿。\n第二天，国王便向全国下达了紧急令，只要谁能将公主给找回来，他便将王位让给他。|n|于是，全国的勇士们都出发了。他们的足迹走遍了全国的各个角落，可一点儿线索都没有找到，时间很快就过去了一个月。\n终于，在国王命令下达的第三十一天，一个从远方归来的人告诉国王，说在海边的一座小岛上，曾看到一群怪物出现过。|n|勇士们又出发了，可是，却没有一个人可以回来，有幸回来的，都再也不敢去了。\n而我们的故事，便是从这里开始……",
    intro = "h|……|f|你醒啦！|h|……你是谁？我在哪里？|f|我是这里的仙子。刚才你被这里的小怪打晕了。|h|剑，剑，我的剑呢？|f|你的剑被他们抢走了，我只来得及把你救出来。|h|那公主呢？我是来救公主的。|f|公主还在塔里。你这样进去，是打不过那些恶魔的。|h|可我答应国王，一定要把公主救出来。|f|放心吧，我会把力量借给你。不过，你得先帮我找回一样东西。|h|什么东西？|f|是一个十字架，中间有一颗红宝石。我的魔力被他们封在了里面。|f|记住：只有用我的魔力，才能打开第二十一层的门。|f|你的剑在三楼，盾在五楼，十字架在七楼。先取回剑和盾吧。|f|这三把钥匙你先拿着。塔里还有许多钥匙，一定要珍惜使用。|f|勇敢地去吧，勇士！",
    fairy_wait = "f|快去找十字架吧。只有把它带回来，我才能恢复魔力。|f|你的剑在三楼，盾在五楼，十字架在七楼。",
    fairy_staff = "f|嗯？你手里的那个东西是什么？|h|这是一位老人交给我的。他让我带来找你。|f|这是仙界的圣物，名叫“灵之杖”。|f|它们一共有三根，分别镶着红、绿、蓝三种宝石。|f|你拿着的是“冰之灵杖”，还应该有“炎之灵杖”和“心之灵杖”。|f|塔的下面封印着魔界世兽“血影”，三根灵杖就是封印的钥匙。|f|快去找十字架吧。等我恢复魔力，才能帮你把灵杖的力量释放出来。|f|切记：没有足够实力之前，不要去二十一层！",
    fairy_cross_only = "h|仙子，我已经把十字架找到了。|f|你做得很好。现在，我就把更强的力量赐予你！|f|……咪啦哆咪哗！|f|好了，你的能力已经提升了。|f|记住：如果没有足够的实力，不要去二十一层。在那里，所有宝物的法力都会失去作用！",
    fairy_cross_ice = "h|仙子，我已经把十字架找到了。|f|你做得很好。现在，我就把更强的力量赐予你！|f|……咪啦哆咪哗！|f|好了，你的能力已经提升了。|f|记住：如果没有足够的实力，不要去二十一层。在那里，所有宝物的法力都会失去作用！|f|快走吧。杀死魔王以后，到第二十二层来找我！",
    fairy_hub_wait = "f|做得很好，你已经消灭了冥灵魔王。|f|快去找另外两根灵杖吧。找齐之后，再来这里找我。|f|只要我还没有解开封印，你就无法战胜最底层的怪物。",
    fairy_hub_finish = "h|快看，我把三根灵杖都找齐了！|f|很好。现在，我们就来解除封印吧。|f|神之灵杖啊，释放你们的魔力吧！|f|……哈哩咪哆唏咪啦！|h|……又是这一套。|f|好了，三根灵杖的魔力都已经开放。|f|公主由我来救。你快去最底层，杀了那个大魔头！|f|记住：进入最后的通道以后，在杀死大魔头之前，你将不能再回来。",
    thief_first = "h|你已经得救了！|t|啊，那真是太好了！我叫杰克，是附近有名的小偷。|t|这次运气不好，刚进来就被抓了。你帮我打开了门，那我就帮你做一件事吧。|h|你会开门吗？|t|那当然。|h|那就请你帮我打开二层的门吧！|t|小意思。不过，如果你能找到嵌了红宝石的铁榔头，我还能帮你打通十八层的路。|t|一会儿我就去把二层的石头打开。找到铁榔头后，记得回来找我！",
    thief_wait = "t|二层的门已经帮你打开了。|t|找到嵌了红宝石的铁榔头以后，再来找我。",
    thief_repair = "h|哈，快看，我找到了什么！|t|太好了，果然是那把铁榔头。|t|好吧，我这就去帮你修好十八层的路面。",
    oldman2 = "h|您已经得救了！|e|哦，我的孩子，真是太感谢你了！|h|快走吧，我还得去救公主。|e|你是来救公主的？为了感谢你，这个就送给你吧。|e|这是我年轻时用过的东西，拿着它去解救公主吧！",
    merchant2 = "h|您已经得救了！|m|哦，是吗！真是太感谢你了！|m|我是个商人，不知为什么被抓到这里来了。|h|快走吧，你已经自由了。|m|那这个东西就给你吧，本来我是准备卖钱的。|m|相信它对你一定很有帮助！",
    oldman15 = "e|年轻人，你终于来到这里了。|e|我有一把非常好的宝剑，可以让你的攻击提升一百二十点。|e|不过，你必须用五百点经验来交换。|e|考虑一下吧。",
    merchant15 = "m|啊哈，欢迎你的到来！|m|我这里有一件非常好的宝物，只要出得起钱，我就卖给你。|h|什么宝物？要多少钱？|m|是这里最好的盾牌，防御可以增加一百二十点，只要五百金币。|m|怎么样？要买下吗？",
    oldman16 = "e|年轻人，你终于来了！|h|您怎么了？|e|我已经快封不住它了。请你把这个东西交给彩蝶仙子。|e|她会告诉你这是什么，有什么用处。|e|快去吧，再迟就来不及了！",
    oldman16_hint = "e|看到前面那个影子了吗？据说它有不可告人的秘密。|h|您还是快离开吧，这里很危险。|e|等等，你胸前的是圣光徽吧？你可以用它查看怪物的信息。|h|明白了，谢谢您。",
    princess = "h|公主！你得救了！|p|啊，你是来救我的吗？|h|是的，我奉国王的命令来救你。快随我出去吧！|p|不，我还不想走。|h|为什么？这里到处都是恶魔。|p|正是因为这样，我才不能离开。我要看着那个恶魔被杀死！|p|如果你能把这座塔里的大恶魔杀死，我就和你一起出去。|h|大恶魔？我已经杀死了一个魔王。|p|你杀死的可能只是一个小队长。真正的大恶魔在塔的深处。|p|他还会变身，变身后的攻击和防御都会大幅提升。你一定要小心！",
    boss16_pre = "b|停止吧，愚蠢的人类！|h|该停止的是你，魔王！快说，公主关在哪里？|b|等你打赢我再说吧！",
    boss19_pre = "h|大魔王，你的死期到了！|b|哈哈哈……别以为蝶仙给了你力量，你就能打败我。|h|废话少说，受死吧！",
    boss19_post = "b|看不出你还有两下子。有本事的话，就来二十一层！|b|在那里，你可以见识到我真正的实力！",
    boss21_post = "b|啊……怎么可能？我怎么会败给你……|b|主人，救……救救我！|b|不，不要这样……",
    boss21_end = "h|魔王已经被消灭了……|o|可是，塔的深处似乎还有一道无法进入的门。|o|也许，还有一段被错过的秘密。",
    final_shadow = "b|哈哈哈！就凭你也想打败我？|h|不过是一团躲在黑暗里的影子！|b|不……我怎么会败给区区一个勇士！",
    final_dragon = "b|愚蠢的人类，竟敢带着三根灵杖闯入禁地！|h|不管你变成什么模样，今天都要结束这一切！|b|不……我怎么会败给区区一个勇士！",
}

local HELP_CARDS = {
    {title = "移动与查看", body = "滑动走一格；单击空地或楼梯逐格寻路，双击瞬移；点其他格子查看详情，取得圣光徽后可看怪物数值。"},
    {title = "经典战斗", body = "撞向可战胜的怪物会进入逐回合战斗，也可点“跳过战斗”或按右键立即结算；勇者先手，升级会提高会心概率。"},
    {title = "钥匙与商店", body = "同色钥匙开启同色门。三层和十一层可用金币强化；五层和十三层的老人可用经验升级或提升攻防。"},
    {title = "主线剧情", body = "替序章的仙子找回七层十字架，救出二层老人和商人、四层小偷与十八层公主，再挑战二十一层魔王。"},
    {title = "一小时", body = "一小时内到达十六层并找到神秘老人，把所得之物交给序章仙子，才能开启二十二层后的隐藏篇章。"},
    {title = "灵杖与地下层", body = "找齐冰、炎、心三根灵杖。直接进入地下层会遇上魔龙；先交给二十二层仙子，再进入则会面对血影。"},
}

local SPEAKERS = {
    h = {"勇士", "hero"},
    f = {"仙子", "fairy"},
    e = {"老者", "elder"},
    m = {"商人", "merchant"},
    t = {"杰克", "thief"},
    p = {"公主", "princess"},
    b = {"恶魔", "monster"},
    o = {"提示", "hint"},
    n = {"旁白", "hint"},
}

local TILE_NAMES = {
    [1] = "砖墙", [2] = "黄门", [3] = "蓝门", [4] = "红门",
    [5] = "石块", [6] = "黄钥匙", [7] = "蓝钥匙", [8] = "红钥匙",
    [9] = "蓝宝石", [10] = "红宝石", [11] = "小体力药水",
    [12] = "大体力药水", [13] = "上楼梯", [14] = "下楼梯",
    [15] = "护栏", [19] = "熔岩", [20] = "塔外", [21] = "商店",
    [22] = "商店", [23] = "商店", [24] = "仙子", [25] = "小偷",
    [26] = "老者", [27] = "商人", [28] = "公主", [30] = "小飞羽",
    [31] = "大飞羽", [32] = "幸运十字架", [33] = "圣水瓶",
    [34] = "圣光徽", [35] = "风之罗盘", [36] = "钥匙盒",
    [38] = "红宝石铁榔头", [39] = "金块", [71] = "铁剑",
    [72] = "钢剑", [73] = "青锋剑", [74] = "圣光剑",
    [75] = "星光神剑", [76] = "铁盾", [77] = "钢盾",
    [78] = "黄金盾", [79] = "星光盾", [80] = "光芒神盾",
    [115] = "铁栅门", [119] = "提示牌", [129] = "提示牌",
    [202] = "炎之灵杖", [203] = "心之灵杖",
}

local ui = {}
local fast_ops = {
    tap = nil,
    tapAt = -10000,
    rawAt = -10000,
    rawTouchAt = -10000,
    walk_touch = false,
    walk_swipe = false,
    save_dirty = false,
    save_dirty_at = nil,
}
local state = nil
local saved_state = nil
local active_cells = nil
local settings = nil
local settings_ops = {
    refresh_values = {30, 60, 90, 120},
}
local screen = "home"
local overlay = nil
local message = ""
local selected = nil
local screen_before_help = "home"
local settings_status = ""
local press_id = nil
local touch_start = nil
local last_ms = nil
local action_counter = 0
local modal_note = ""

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
    return #content * math.floor(size * 0.62)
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

local function wrap_paragraph(content, size, bold, max_width)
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
            current = character
        else
            current = candidate
        end
        index = index + char_length
    end
    if current ~= "" then
        lines[#lines + 1] = current
    end
    return lines
end

local function wrap_lines(content, size, bold, max_width)
    local output = {}
    local source = tostring(content or "")
    local start = 1
    while true do
        local newline = source:find("\n", start, true)
        local paragraph = newline
            and source:sub(start, newline - 1)
            or source:sub(start)
        if paragraph == "" then
            output[#output + 1] = ""
        else
            for _, line in ipairs(wrap_paragraph(
                paragraph,
                size,
                bold,
                max_width
            )) do
                output[#output + 1] = line
            end
        end
        if not newline then
            break
        end
        start = newline + 1
    end
    return output
end

local function draw_text_block(content, x, y, size, bold, color,
    max_width, max_lines, line_gap)
    local lines = wrap_lines(content, size, bold, max_width)
    local step = math.floor(size * 1.15) + (line_gap or 5)
    local count = math.min(#lines, max_lines or #lines)
    for index = 1, count do
        gfx.text(
            x,
            y + (index - 1) * step,
            lines[index],
            size,
            bold,
            color,
            0,
            max_width
        )
    end
    return y + count * step
end

local function split_pipes(content)
    local parts = {}
    local start = 1
    while true do
        local separator = content:find("|", start, true)
        if not separator then
            parts[#parts + 1] = content:sub(start)
            break
        end
        parts[#parts + 1] = content:sub(start, separator - 1)
        start = separator + 1
    end
    return parts
end

local function parse_story(key)
    local packed = STORY[key]
    if not packed then
        return {{speaker = "o", text = ""}}
    end
    local parts = split_pipes(packed)
    local pages = {}
    local index = 1
    while index <= #parts do
        local code = parts[index] or "o"
        local text = parts[index + 1] or ""
        pages[#pages + 1] = {speaker = code, text = text}
        index = index + 2
    end
    if #pages == 0 then
        pages[1] = {speaker = "o", text = packed}
    end
    return pages
end

local function num3(value)
    if value < 10 then
        return "00" .. value
    elseif value < 100 then
        return "0" .. value
    end
    return tostring(value)
end

local function encode_cells(cells)
    local parts = {}
    for index = 1, CELL_COUNT do
        parts[index] = num3(cells[index] or 0)
    end
    return table.concat(parts)
end

local function valid_floor_string(value)
    return type(value) == "string"
        and #value == CELL_COUNT * 3
        and value:match("^%d+$") ~= nil
end

local function decode_cells(value)
    local cells = {}
    for index = 1, CELL_COUNT do
        local start = (index - 1) * 3 + 1
        cells[index] = tonumber(value:sub(start, start + 2)) or 0
    end
    return cells
end

local function index_of(row, column)
    return row * GRID + column + 1
end

local function row_col_of(index)
    local zero = index - 1
    return math.floor(zero / GRID), zero % GRID
end

local function flags_default()
    return {
        intro_done = false,
        thief = 0,
        cross = false,
        cross_done = false,
        ice_pending = false,
        ice = false,
        fire = false,
        heart = false,
        gave_staves = false,
        hidden = false,
        emblem = false,
        compass = false,
        hammer = false,
        timeout = false,
        phase16 = false,
        phase19 = false,
        phase21 = false,
        boss16_seen = false,
        boss19_seen = false,
        boss21_done = false,
        rune = false,
        princess = false,
        dragon = false,
    }
end

local function new_state()
    return {
        version = SAVE_VERSION,
        floor = 0,
        x = 5,
        y = 10,
        lv = 1,
        hp = 1000,
        atk = 10,
        def = 10,
        gold = 0,
        exp = 0,
        mp = 0,
        yk = 0,
        bk = 0,
        rk = 0,
        time = 0,
        maps = {},
        visited = {["0"] = true},
        flags = flags_default(),
        finished = false,
    }
end

local function sanitize_save(raw)
    if type(raw) ~= "table" or raw.version ~= SAVE_VERSION then
        return nil
    end
    local result = new_state()
    result.floor = safe_int(raw.floor, 0, 0, LAST_FLOOR)
    result.x = safe_int(raw.x, 5, 0, GRID - 1)
    result.y = safe_int(raw.y, 9, 0, GRID - 1)
    result.lv = safe_int(raw.lv, 1, 1, 1000000)
    result.hp = safe_int(raw.hp, 1000, 1, 1000000000)
    result.atk = safe_int(raw.atk, 10, 0, 100000000)
    result.def = safe_int(raw.def, 10, 0, 100000000)
    result.gold = safe_int(raw.gold, 0, 0, 100000000)
    result.exp = safe_int(raw.exp, 0, 0, 100000000)
    result.mp = safe_int(raw.mp, 0, 0, 100000000)
    result.yk = safe_int(raw.yk, 0, 0, 100000)
    result.bk = safe_int(raw.bk, 0, 0, 100000)
    result.rk = safe_int(raw.rk, 0, 0, 100000)
    result.time = safe_int(raw.time, 0, 0, 1000000000)
    result.finished = raw.finished == true
    result.maps = {}
    if type(raw.maps) == "table" then
        for key, value in pairs(raw.maps) do
            local floor = tonumber(key)
            if floor and floor >= 0 and floor <= LAST_FLOOR
                and valid_floor_string(value) then
                result.maps[tostring(math.floor(floor))] = value
            end
        end
    end
    result.visited = {}
    if type(raw.visited) == "table" then
        for key, value in pairs(raw.visited) do
            local floor = tonumber(key)
            if value == true and floor and floor >= 0
                and floor <= LAST_FLOOR then
                result.visited[tostring(math.floor(floor))] = true
            end
        end
    end
    result.visited[tostring(result.floor)] = true
    local source_flags = type(raw.flags) == "table" and raw.flags or {}
    local flags = flags_default()
    for key, value in pairs(flags) do
        if type(value) == "boolean" then
            flags[key] = source_flags[key] == true
        end
    end
    flags.thief = safe_int(source_flags.thief, 0, 0, 2)
    result.flags = flags
    return result
end

local function load_saved_state(path)
    local raw = fs.read(path or SAVE_FILE)
    if not raw then
        return nil
    end
    local ok, decoded = pcall(json.decode, raw)
    if not ok then
        return nil
    end
    return sanitize_save(decoded)
end

fast_ops.slot_path = function(slot)
    if slot == 1 then
        return SAVE_FILE
    end
    return "slot" .. slot .. ".json"
end

fast_ops.write_slot_summary = function(slot)
    if not state then
        return
    end
    local summary = {
        floor = state.floor,
        x = state.x,
        y = state.y,
        lv = state.lv,
        hp = state.hp,
        atk = state.atk,
        def = state.def,
        gold = state.gold,
        exp = state.exp,
        yk = state.yk,
        bk = state.bk,
        rk = state.rk,
        time = state.time,
        finished = state.finished,
    }
    local ok, encoded = pcall(json.encode, summary)
    if ok and type(encoded) == "string" then
        pcall(
            fs.write,
            fast_ops.slot_path(slot) .. ".meta",
            encoded
        )
    end
end

settings_ops.new = function()
    return {
        version = SETTINGS_VERSION,
        auto_skip_battle = false,
        auto_skip_result = true,
        battle_speed = "normal",
        bgm = true,
        sound = true,
        gesture_hint = true,
        item_popup = true,
        full_refresh_steps = 30,
    }
end

settings_ops.sanitize = function(raw)
    local result = settings_ops.new()
    if type(raw) ~= "table" then
        return result
    end
    result.auto_skip_battle = raw.auto_skip_battle == true
    result.auto_skip_result = raw.auto_skip_result ~= false
    result.battle_speed = raw.battle_speed == "fast" and "fast" or "normal"
    result.bgm = raw.bgm ~= false
    result.sound = raw.sound ~= false
    result.gesture_hint = raw.gesture_hint ~= false
    result.item_popup = raw.item_popup ~= false
    local refresh_steps = tonumber(raw.full_refresh_steps)
    if refresh_steps == 30
        or refresh_steps == 60
        or refresh_steps == 90
        or refresh_steps == 120 then
        result.full_refresh_steps = refresh_steps
    end
    return result
end

settings_ops.load = function()
    local raw = fs.read(SETTINGS_FILE)
    if not raw then
        return settings_ops.new()
    end
    local ok, decoded = pcall(json.decode, raw)
    if not ok then
        return settings_ops.new()
    end
    return settings_ops.sanitize(decoded)
end

settings_ops.save = function()
    local ok, encoded = pcall(json.encode, settings)
    if ok and type(encoded) == "string" then
        pcall(fs.write, SETTINGS_FILE, encoded)
    end
end

local audio_ops = {
    timer_owner = "idle",
    index = 1,
    sequence = nil,
    sequence_at = 1,
    pending_burst = nil,
    transition_delay = 450,
    dialogue_delay = 260,
    bgm_step = 220,
    bgm = {
        {440, 2}, {659, 1}, {587, 1}, {523, 2}, {494, 1}, {440, 1},
        {330, 2}, {440, 1}, {523, 1}, {659, 2}, {587, 1}, {523, 1},
        {349, 2}, {523, 1}, {440, 1}, {392, 2}, {330, 1}, {392, 1},
        {440, 1}, {494, 1}, {523, 1}, {587, 1}, {659, 2}, {0, 2},
        {659, 1}, {784, 1}, {698, 1}, {659, 1}, {587, 2}, {523, 1},
        {494, 1}, {523, 1}, {587, 1}, {659, 1}, {698, 1}, {784, 2},
        {659, 2}, {587, 1}, {523, 1}, {494, 1}, {440, 1}, {440, 2},
        {0, 2},
    },
    sfx_tracks = {
        door = {392, 35, 22, 523, 40, 22, 784, 75, 28},
        gate = {300, 40, 20, 420, 65, 28},
        stairs_up = {392, 30, 16, 523, 30, 16, 659, 40, 18, 880, 75, 24},
        stairs_down = {784, 35, 18, 587, 30, 16, 440, 35, 18, 330, 75, 24},
        pickup = {659, 35, 18, 880, 40, 18, 1175, 80, 26},
        treasure = {523, 30, 14, 659, 30, 14, 784, 35, 16, 1047, 85, 28},
        buy = {880, 35, 18, 1175, 70, 26},
        denied = {280, 35, 18, 220, 65, 26},
        magic = {587, 30, 14, 880, 30, 14, 1175, 40, 16, 1568, 85, 28},
        ui = {880, 16, 10},
    },
    burst_tracks = {
        battle_start = {220, 45, 330, 35, 440, 35, 660, 65},
        enter_start = {392, 28, 523, 28, 659, 32, 784, 62},
        enter_continue = {523, 24, 659, 24, 784, 52},
        dialogue = {659, 24, 784, 24, 988, 48},
        blocked = {220, 24, 200, 52},
        attack = {880, 14, 1319, 14, 1760, 26},
        counter = {330, 22, 262, 22, 220, 48},
        crit = {1760, 14, 1319, 14, 1760, 14, 2093, 34},
        skip = {1319, 16, 1047, 16, 784, 28},
        settle = {784, 22, 988, 22, 1319, 26, 1568, 44},
        victory = {523, 30, 659, 30, 784, 30, 1047, 40, 1319, 70},
        defeat = {440, 40, 349, 40, 294, 45, 220, 75},
        reward = {1047, 28, 1319, 32, 1568, 55},
    },
}

audio_ops.timer_set = function(owner, delay)
    if owner ~= "transition" then
        audio_ops.pending_burst = nil
    end
    delay = math.max(1, math.floor(delay))
    audio_ops.timer_owner = owner
    if sys.set_timer then
        pcall(sys.set_timer, delay)
    end
end

audio_ops.timer_clear = function(owner)
    if owner and audio_ops.timer_owner ~= owner then
        return
    end
    audio_ops.timer_owner = "idle"
    if sys.set_timer then
        pcall(sys.set_timer, 0)
    end
end

audio_ops.tone = function(frequency, duration, music)
    if not settings
        or (not music and not settings.sound)
        or not sys.beep then
        return
    end
    pcall(
        sys.beep,
        math.floor(clamp(frequency, 200, 8000)),
        math.floor(clamp(duration, 10, 1500))
    )
end

audio_ops.game_busy = function()
    if fast_ops.walk then
        return true
    end
    if audio_ops.timer_owner == "battle"
        or audio_ops.timer_owner == "walk" then
        return true
    end
    return screen == "game"
        and overlay
        and overlay.kind == "battle"
        and (overlay.phase == "hero" or overlay.phase == "monster")
end

audio_ops.should_play_bgm = function()
    return settings
        and settings.bgm
        and sys.beep
        and sys.set_timer
        and screen == "home"
        and not overlay
end

audio_ops.set_next_sfx = function(allow_timer)
    local track = audio_ops.sequence
    local position = audio_ops.sequence_at
    if not track or not position then
        return
    end
    local frequency = track[position]
    local duration = track[position + 1]
    local gap = track[position + 2] or 16
    audio_ops.tone(frequency, duration)
    local next_position = position + 3
    if allow_timer and next_position <= #track then
        audio_ops.sequence_at = next_position
        audio_ops.timer_set("sfx", gap)
        return
    end
    audio_ops.sequence = nil
    audio_ops.sequence_at = 1
    if audio_ops.timer_owner == "sfx" then
        audio_ops.timer_clear("sfx")
    end
end

audio_ops.sfx = function(name)
    if not settings or not settings.sound then
        return
    end
    local track = audio_ops.sfx_tracks[name]
    if not track then
        return
    end
    if audio_ops.timer_owner == "transition" then
        audio_ops.pending_burst = nil
        audio_ops.timer_clear("transition")
    end
    audio_ops.sequence = track
    audio_ops.sequence_at = 1
    audio_ops.set_next_sfx(
        sys.set_timer and not audio_ops.game_busy()
    )
end

audio_ops.burst = function(name)
    if not settings or not settings.sound then
        return
    end
    audio_ops.pending_burst = nil
    if audio_ops.timer_owner == "transition" then
        audio_ops.timer_clear("transition")
    end
    local track = audio_ops.burst_tracks[name]
    if not track then
        return
    end
    audio_ops.sequence = nil
    audio_ops.sequence_at = 1
    if audio_ops.timer_owner == "sfx" then
        audio_ops.timer_clear("sfx")
    end
    for index = 1, #track, 2 do
        audio_ops.tone(track[index], track[index + 1])
    end
end

audio_ops.delay_burst = function(name, delay)
    if not settings or not settings.sound then
        return
    end
    audio_ops.pending_burst = name
    audio_ops.timer_set(
        "transition",
        delay or audio_ops.transition_delay
    )
end

audio_ops.start_note = function()
    local note = audio_ops.bgm[audio_ops.index]
    audio_ops.index = audio_ops.index % #audio_ops.bgm + 1
    local slot = note[2] * audio_ops.bgm_step
    local started = current_ms()
    if note[1] > 0 then
        audio_ops.tone(note[1], math.floor(slot * 0.2), true)
    end
    local elapsed = current_ms() - started
    local delay = slot - elapsed
    if delay < 20 then
        delay = 20
    end
    audio_ops.timer_set("music", delay)
end

audio_ops.sync = function()
    if not audio_ops.should_play_bgm() then
        if audio_ops.timer_owner == "music" then
            audio_ops.timer_clear("music")
            if sys.beep_stop then
                pcall(sys.beep_stop)
            end
        end
        return
    end
    if audio_ops.timer_owner == "sfx" then
        audio_ops.sequence = nil
        audio_ops.sequence_at = 1
        audio_ops.timer_clear("sfx")
    end
    if audio_ops.timer_owner == "music" then
        return
    end
    audio_ops.start_note()
end

audio_ops.tick = function()
    local owner = audio_ops.timer_owner
    if owner == "music" then
        audio_ops.timer_clear("music")
        if audio_ops.should_play_bgm() then
            audio_ops.start_note()
        end
        return
    end
    if owner ~= "sfx" then
        return
    end
    audio_ops.timer_clear("sfx")
    if not audio_ops.sequence then
        return
    end
    if audio_ops.game_busy() then
        audio_ops.sequence = nil
        audio_ops.sequence_at = 1
        return
    end
    audio_ops.set_next_sfx(true)
end

audio_ops.stop = function()
    audio_ops.sequence = nil
    audio_ops.sequence_at = 1
    audio_ops.pending_burst = nil
    if audio_ops.timer_owner == "music"
        or audio_ops.timer_owner == "sfx"
        or audio_ops.timer_owner == "transition" then
        audio_ops.timer_clear(audio_ops.timer_owner)
    end
    if sys.beep_stop then
        pcall(sys.beep_stop)
    end
end

audio_ops.resume_after_wake = function()
    if audio_ops.timer_owner == "music"
        or audio_ops.timer_owner == "sfx"
        or audio_ops.timer_owner == "transition" then
        audio_ops.timer_clear(audio_ops.timer_owner)
    end
    audio_ops.sequence = nil
    audio_ops.sequence_at = 1
    audio_ops.pending_burst = nil
    audio_ops.sync()
end

local function static_cells(floor)
    return decode_cells(MAP_DATA[floor + 1] or MAP_DATA[1])
end

local function store_active_floor()
    if state and active_cells then
        local key = tostring(state.floor)
        state.maps[key] = encode_cells(active_cells)
        state.visited[key] = true
    end
end

local function persist(path)
    if not state then
        return false
    end
    store_active_floor()
    local ok, encoded = pcall(json.encode, state)
    if ok and type(encoded) == "string" then
        local written = pcall(fs.write, path or SAVE_FILE, encoded)
        if written and (not path or path == SAVE_FILE) then
            fast_ops.save_dirty = false
            fast_ops.save_dirty_at = nil
        end
        return written
    end
    return false
end

fast_ops.mark_dirty = function()
    if not state then
        return
    end
    fast_ops.save_dirty = true
    if not fast_ops.save_dirty_at then
        fast_ops.save_dirty_at = current_ms()
    end
end

fast_ops.maybe_persist = function()
    if not state or not fast_ops.save_dirty then
        return
    end
    local now = current_ms()
    local since = fast_ops.save_dirty_at or now
    if now - since >= 30000 then
        persist()
    end
end

local function load_active_floor(floor)
    local packed = state.maps[tostring(floor)]
    if valid_floor_string(packed) then
        return decode_cells(packed)
    end
    return static_cells(floor)
end

local function get_cell(floor, row, column)
    if not state then
        return static_cells(floor)[index_of(row, column)]
    end
    if floor == state.floor and active_cells then
        return active_cells[index_of(row, column)] or 0
    end
    local packed = state.maps[tostring(floor)]
    local cells = valid_floor_string(packed)
        and decode_cells(packed)
        or static_cells(floor)
    return cells[index_of(row, column)] or 0
end

local function set_cell(floor, row, column, value)
    local index = index_of(row, column)
    if state and floor == state.floor and active_cells then
        active_cells[index] = value
        return
    end
    local packed = state and state.maps[tostring(floor)]
    local cells = valid_floor_string(packed)
        and decode_cells(packed)
        or static_cells(floor)
    cells[index] = value
    if state then
        state.maps[tostring(floor)] = encode_cells(cells)
    end
end

local function find_marker(cells, marker)
    for row = 0, GRID - 1 do
        for column = 0, GRID - 1 do
            if cells[index_of(row, column)] == marker then
                return column, row
            end
        end
    end
    return nil, nil
end

local function find_passable(cells)
    local preferred = {0, 99, 97, 98}
    for _, marker in ipairs(preferred) do
        local column, row = find_marker(cells, marker)
        if column then
            return column, row
        end
    end
    return 5, 9
end

local function enter_floor(target, marker)
    if not state then
        return
    end
    store_active_floor()
    local cells = load_active_floor(target)
    local column, row = find_marker(cells, marker)
    if not column then
        column, row = find_passable(cells)
    end
    state.floor = target
    state.x = column
    state.y = row
    state.visited[tostring(target)] = true
    active_cells = cells
    selected = nil
end

local function floor_label(floor)
    if floor == 0 then
        return "序章"
    elseif floor >= 23 and floor <= 25 then
        return "第 23 层"
    elseif floor == 26 then
        return "地下层"
    end
    return "第 " .. floor .. " 层"
end

local function jump_label(floor)
    if floor == 23 then
        return "23层·左"
    elseif floor == 24 then
        return "23层·主"
    elseif floor == 25 then
        return "23层·右"
    end
    return floor_label(floor)
end

local function floor_note(floor)
    if floor == 0 then
        return "与仙子交谈，取回三把钥匙。"
    elseif floor == 2 then
        return "二层有两名等待救援的人。"
    elseif floor == 3 then
        return "商店可用金币提升能力。"
    elseif floor == 4 then
        return "小偷杰克也许能帮上忙。"
    elseif floor == 5 then
        return "老人和商人提供不同的交易。"
    elseif floor == 7 then
        return "仙子的十字架就在这一层。"
    elseif floor == 9 then
        return "顶层角落藏着风之罗盘。"
    elseif floor == 11 then
        return "更强的商店已经开放。"
    elseif floor == 12 then
        return "商人愿意收购多余钥匙。"
    elseif floor == 16 then
        return "一小时内找到神秘老人。"
    elseif floor == 18 then
        return "修好路面，救出公主。"
    elseif floor == 19 then
        return "冥灵魔王守在宝物之间。"
    elseif floor == 21 then
        return "在这里，所有宝物的法力都会失效。"
    elseif floor == 22 then
        return "三座楼梯通往第23层的不同区域。"
    elseif floor == 23 then
        return "炎之灵杖就在魔王身后。"
    elseif floor == 24 then
        return "石台之后，是最后的通道。"
    elseif floor == 25 then
        return "心之灵杖就在走廊尽头。"
    elseif floor == 26 then
        return "最后的敌人正在等待。"
    end
    return "探索本层，寻找通往上一层的楼梯。"
end

local function format_time(ms)
    local seconds = math.floor((ms or 0) / 1000)
    local minutes = math.floor(seconds / 60)
    seconds = seconds % 60
    local function pad(value)
        if value < 10 then
            return "0" .. value
        end
        return tostring(value)
    end
    return pad(minutes) .. ":" .. pad(seconds)
end

local function all_staves()
    return state
        and state.flags.ice
        and state.flags.fire
        and state.flags.heart
end

local function tick_time()
    if not state or state.finished then
        return
    end
    local now = current_ms()
    if not last_ms then
        last_ms = now
        return
    end
    local delta = now - last_ms
    last_ms = now
    if delta < 0 then
        delta = 0
    end
    state.time = state.time + delta
    if not state.flags.timeout and state.time >= HIDDEN_LIMIT_MS then
        state.flags.timeout = true
        if get_cell(16, 4, 4) == 26 then
            set_cell(16, 4, 4, 1)
        end
        message = "一小时过去了，十六层的神秘老人已经不见踪影。"
    end
    fast_ops.maybe_persist()
end

local function tile_monster_index(tile)
    if tile >= 40 and tile <= 70 then
        return tile - 40
    elseif tile == 188 then
        return 31
    elseif tile == 198 then
        return 32
    end
    return nil
end

local function special_scaled(index)
    return index == 13 or index == 17 or index == 18 or index == 22
end

local function get_monster(index)
    local base = MONSTERS[index + 1]
    if not base then
        return nil
    end
    local hp, atk, def, gold, exp = base[1], base[2], base[3], base[4], base[5]
    local flags = state and state.flags or nil
    if flags and flags.phase16 and special_scaled(index) then
        hp = hp + math.floor(hp / 3)
        atk = atk + math.floor(atk / 3)
        def = def + math.floor(def / 3)
        gold = gold + math.floor(gold / 3)
        exp = exp + math.floor(exp / 3)
    end
    if flags and flags.phase19 and index == 19 then
        hp = hp + math.floor(hp / 2)
        atk = atk + math.floor(atk / 2)
        def = def + math.floor(def / 2)
        gold = gold + math.floor(gold / 4)
        exp = exp + math.floor(exp / 4)
    end
    if flags and flags.phase21 and special_scaled(index) then
        hp = hp + math.floor(hp / 2)
        atk = atk + atk
        def = def + def
        gold = gold + math.floor(gold / 4)
        exp = exp + math.floor(exp / 4)
    end
    if flags and flags.phase21 and index == 19 then
        hp = hp + math.floor(hp / 3)
        atk = atk + math.floor(atk / 3)
        def = def + math.floor(def / 3)
        gold = gold + math.floor(gold / 4)
        exp = exp + math.floor(exp / 4)
    end
    return {
        hp = hp,
        atk = atk,
        def = def,
        gold = gold,
        exp = exp,
        name = base[6],
        family = base[7],
    }
end

local battle_ops = {
    step_ms = 800,
    refreshes = 0,
}

battle_ops.special_loss = function(index, hp)
    if index == 20 then
        return 100
    elseif index == 12 then
        return 300
    elseif index == 10 then
        return math.floor(hp / 4)
    elseif index == 17 then
        return math.floor(hp / 3)
    end
    return 0
end

local function battle_loss(index)
    local monster = get_monster(index)
    if not monster or not state or state.atk <= monster.def then
        return nil, monster
    end
    local units = math.floor(monster.hp / (state.atk - monster.def))
    local damage = math.max(0, monster.atk - state.def)
    local loss = units * damage
    loss = loss + battle_ops.special_loss(index, state.hp)
    return loss, monster
end

battle_ops.stop_timer = function()
    battle_ops.awaiting_start = false
    audio_ops.timer_clear("battle")
end

battle_ops.start_timer = function()
    local delay = overlay and overlay.tick_ms or battle_ops.step_ms
    audio_ops.timer_set("battle", delay)
end

battle_ops.maybe_start_timer = function()
    if battle_ops.awaiting_start
        and screen == "game"
        and overlay
        and overlay.kind == "battle"
        and (overlay.phase == "hero" or overlay.phase == "monster") then
        battle_ops.awaiting_start = false
        battle_ops.start_timer()
    end
end

battle_ops.build_context = function(floor, row, column, tile, index, monster)
    local special = battle_ops.special_loss(index, state.hp)
    return {
        kind = "battle",
        floor = floor,
        row = row,
        column = column,
        tile = tile,
        monster_index = index,
        monster = monster,
        phase = "hero",
        round = 1,
        previous_hp = state.hp,
        hero_hp = state.hp - special,
        hero_atk = state.atk,
        hero_def = state.def,
        hero_lv = state.lv,
        monster_hp = monster.hp,
        special_loss = special,
        last_event = special > 0
            and ("特殊伤害 -" .. special .. "，勇士先攻")
            or "勇士先攻",
        last_target = special > 0 and "hero" or nil,
        last_damage = special > 0 and special or nil,
        tick_ms = settings and settings.battle_speed == "fast"
            and 1000
            or 1200,
    }
end

battle_ops.start = function(floor, row, column, tile, index, monster)
    overlay = battle_ops.build_context(
        floor,
        row,
        column,
        tile,
        index,
        monster
    )
    battle_ops.refreshes = 0
    battle_ops.touch_paused = false
    battle_ops.awaiting_start = true
    audio_ops.burst("battle_start")
    return true
end

battle_ops.auto_skip = function(floor, row, column, tile, index, monster)
    overlay = battle_ops.build_context(
        floor,
        row,
        column,
        tile,
        index,
        monster
    )
    battle_ops.stop_timer()
    audio_ops.burst("skip")
    local guard = 0
    while overlay.phase == "hero" or overlay.phase == "monster" do
        if not battle_ops.step() then
            break
        end
        guard = guard + 1
        if guard > 100002 then
            overlay.phase = "defeat"
            break
        end
    end
    if overlay.phase == "victory" then
        audio_ops.burst("victory")
        if settings and settings.auto_skip_result == false then
            local context = overlay
            overlay = nil
            battle_ops.stop_timer()
            battle_ops.apply(context)
            return true
        end
        overlay.kind = "battle_result"
        overlay.last_event = "击败 " .. monster.name
    else
        overlay.kind = "battle"
        overlay.phase = "defeat"
        audio_ops.burst("defeat")
    end
    return true
end

local function item_detail(tile, floor, row, column)
    if tile == 5 then
        if floor == 24 and row == 6 and column == 5 then
            return "石台后的通道似乎需要三根灵杖才能开启。"
        end
        return "沉重的石块，普通攻击无法移动它。"
    elseif tile == 2 then
        return "需要一把黄钥匙。"
    elseif tile == 3 then
        return "需要一把蓝钥匙。"
    elseif tile == 4 then
        return "需要一把红钥匙。"
    elseif tile == 6 then
        return "拾取后黄钥匙 +1。"
    elseif tile == 7 then
        return "拾取后蓝钥匙 +1。"
    elseif tile == 8 then
        return "拾取后红钥匙 +1。"
    elseif tile == 9 then
        return "拾取后防御 +3。"
    elseif tile == 10 then
        return "拾取后攻击 +3。"
    elseif tile == 11 then
        return "拾取后生命 +200。"
    elseif tile == 12 then
        return "拾取后生命 +500。"
    elseif tile == 30 then
        return "等级 +1，生命 +1000，攻击 +10，防御 +10。"
    elseif tile == 31 then
        return "等级 +3，生命 +3000，攻击 +30，防御 +30。"
    elseif tile == 32 then
        return "把它交给序章里的仙子，可将生命、攻击、防御各提升三分之一。交得越晚，收益越高。"
    elseif tile == 33 then
        return "生命值立刻翻倍。越晚使用，收益越高。"
    elseif tile == 34 then
        return "取得后可在本应用查看怪物的生命、攻防与预计损血。"
    elseif tile == 35 then
        return "取得后可在到过的楼层间自由传送。"
    elseif tile == 36 then
        return "黄、蓝、红钥匙各 +1。"
    elseif tile == 38 then
        return "交给四层的小偷，可以修好十八层的隐藏路面。"
    elseif tile == 39 then
        return "金币 +300。"
    elseif tile == 71 or tile == 72 or tile == 73
        or tile == 74 or tile == 75 then
        local values = {71, 10, 72, 40, 73, 70, 74, 110, 75, 150}
        local bonus = 0
        for index = 1, #values, 2 do
            if values[index] == tile then
                bonus = values[index + 1]
            end
        end
        return "攻击 +" .. bonus .. "。"
    elseif tile >= 76 and tile <= 80 then
        local values = {76, 10, 77, 30, 78, 85, 79, 120, 80, 190}
        local bonus = 0
        for index = 1, #values, 2 do
            if values[index] == tile then
                bonus = values[index + 1]
            end
        end
        return "防御 +" .. bonus .. "。"
    elseif tile == 115 then
        return "挡住道路的铁栅门，直接撞击即可打开。"
    elseif tile == 119 or tile == 129 then
        return "靠近后会触发一段重要对话。"
    elseif tile == 202 then
        return "三根灵杖之一。集齐后可前往第二十二层找仙子。"
    elseif tile == 203 then
        return "三根灵杖之一。集齐后可前往第二十二层找仙子。"
    elseif tile == 13 then
        return "通往上一层。"
    elseif tile == 14 then
        return "返回下一层。"
    end
    return ""
end

local function describe_tile(tile, floor, row, column)
    local monster_index = tile_monster_index(tile)
    if monster_index then
        local monster = get_monster(monster_index)
        if not state or not state.flags.emblem then
            return "未知怪物", "取得圣光徽后，才能查看怪物的详细资料。"
        end
        local loss = battle_loss(monster_index)
        local loss_text = loss and tostring(loss) or "无法战胜"
        return monster.name,
            "生命 " .. monster.hp
            .. "  攻击 " .. monster.atk
            .. "  防御 " .. monster.def
            .. "\n金币 " .. monster.gold
            .. "  经验 " .. monster.exp
            .. "  预计损血 " .. loss_text
    end
    if tile == 24 then
        return "仙子", floor == 0
            and "把十字架带回来，她就会赐予你更强的力量。"
            or "她似乎知道灵杖与地下层的秘密。"
    elseif tile == 25 then
        return "小偷杰克", "他答应帮你打开二层的门，还想要一把红宝石铁榔头。"
    elseif tile == 26 then
        return "老者", "不同楼层的老者会给予宝物或提供经验交易。"
    elseif tile == 27 then
        return "商人", "不同楼层的商人会出售钥匙、宝物或收购多余钥匙。"
    elseif tile == 28 then
        return "公主", "她被困在十八层，似乎还有话要说。"
    elseif tile >= 181 and tile <= 199 then
        local final_name = tile >= 191 and tile <= 199
            and "魔龙" or "血影"
        if state and state.flags.emblem then
            local monster = get_monster(tile == 198 and 32 or 31)
            return final_name,
                "生命 " .. monster.hp
                .. "  攻击 " .. monster.atk
                .. "  防御 " .. monster.def
                .. "\n从正面中央挑战它。"
        end
        return final_name, "地下层的最终首领。"
    end
    local name = TILE_NAMES[tile]
        or (tile == 0 and "空地")
        or (tile >= 97 and tile <= 99 and "地面")
        or "未知"
    return name, item_detail(tile, floor, row, column)
end

local function set_selected(row, column)
    selected = {row = row, column = column}
    message = ""
end

local function current_floor_cells()
    return active_cells or static_cells(state and state.floor or 0)
end

local function floor_monster_types(floor)
    local packed = state and state.maps[tostring(floor)]
    local cells = floor == state.floor and active_cells
        or (valid_floor_string(packed) and decode_cells(packed)
            or static_cells(floor))
    local seen = {}
    local result = {}
    for index = 1, CELL_COUNT do
        local monster_index = tile_monster_index(cells[index])
        if monster_index and not seen[monster_index] then
            seen[monster_index] = true
            result[#result + 1] = monster_index
        end
    end
    table.sort(result)
    return result
end

local function start_dialogue(key, callback, fullscreen)
    overlay = {
        kind = "dialogue",
        fullscreen = fullscreen == true,
        pages = parse_story(key),
        index = 1,
        callback = callback,
    }
    if not overlay.fullscreen then
        audio_ops.delay_burst(
            "dialogue",
            audio_ops.dialogue_delay
        )
    end
end

local function start_info(title, body, callback)
    overlay = {
        kind = "info",
        title = title,
        body = body,
        callback = callback,
    }
end

local function start_notice(text, detail, callback)
    overlay = {
        kind = "notice",
        text = text,
        detail = detail or "",
        callback = callback,
    }
end

local function show_item_notice(text, detail, callback)
    if settings and settings.item_popup then
        start_notice(text, detail, callback)
        return true
    end
    return false
end

local function shop_spec(kind)
    if kind == "gold3" then
        return {
            title = "三层商店",
            subtitle = "每次强化需要 25 金币",
            currency = "gold",
            options = {
                {label = "增加 800 点生命", cost = 25, action = "hp", value = 800},
                {label = "增加 4 点攻击", cost = 25, action = "atk", value = 4},
                {label = "增加 4 点防御", cost = 25, action = "def", value = 4},
            },
        }
    elseif kind == "gold11" then
        return {
            title = "十一层商店",
            subtitle = "每次强化需要 100 金币",
            currency = "gold",
            options = {
                {label = "增加 4000 点生命", cost = 100, action = "hp", value = 4000},
                {label = "增加 20 点攻击", cost = 100, action = "atk", value = 20},
                {label = "增加 20 点防御", cost = 100, action = "def", value = 20},
            },
        }
    elseif kind == "exp5" then
        return {
            title = "五层神秘老人",
            subtitle = "用经验换取成长",
            currency = "exp",
            options = {
                {
                    label = "提升一级",
                    detail = "生命 +1000，攻击 +7，防御 +7",
                    cost = 100,
                    action = "level",
                    value = 1,
                    bonus_hp = 1000,
                    bonus_atk = 7,
                    bonus_def = 7,
                },
                {label = "增加 5 点攻击", cost = 30, action = "atk", value = 5},
                {label = "增加 5 点防御", cost = 30, action = "def", value = 5},
            },
        }
    elseif kind == "exp13" then
        return {
            title = "十三层神秘老人",
            subtitle = "用经验换取更强的成长",
            currency = "exp",
            options = {
                {
                    label = "提升三级",
                    detail = "生命 +3000，攻击 +20，防御 +20",
                    cost = 270,
                    action = "level",
                    value = 3,
                    bonus_hp = 3000,
                    bonus_atk = 20,
                    bonus_def = 20,
                },
                {label = "增加 17 点攻击", cost = 95, action = "atk", value = 17},
                {label = "增加 17 点防御", cost = 95, action = "def", value = 17},
            },
        }
    elseif kind == "keybuy5" then
        return {
            title = "五层钥匙商人",
            subtitle = "金币购买钥匙",
            currency = "gold",
            options = {
                {label = "购买 1 把黄钥匙", cost = 10, action = "buy_y"},
                {label = "购买 1 把蓝钥匙", cost = 50, action = "buy_b"},
                {label = "购买 1 把红钥匙", cost = 100, action = "buy_r"},
            },
        }
    elseif kind == "keysell12" then
        return {
            title = "十二层钥匙商人",
            subtitle = "出售多余钥匙换取金币",
            currency = "keys",
            options = {
                {label = "卖出 1 把黄钥匙", cost = 7, action = "sell_y", key = "yk"},
                {label = "卖出 1 把蓝钥匙", cost = 35, action = "sell_b", key = "bk"},
                {label = "卖出 1 把红钥匙", cost = 70, action = "sell_r", key = "rk"},
            },
        }
    elseif kind == "sword15" then
        return {
            title = "圣光剑",
            subtitle = "攻击 +120 · 需要 500 经验",
            currency = "exp",
            one_time = {floor = 15, row = 3, column = 4},
            options = {
                {label = "用 500 经验换取圣光剑", cost = 500, action = "atk", value = 120},
            },
        }
    elseif kind == "shield15" then
        return {
            title = "星光盾",
            subtitle = "防御 +120 · 需要 500 金币",
            currency = "gold",
            one_time = {floor = 15, row = 3, column = 6},
            options = {
                {label = "用 500 金币买下星光盾", cost = 500, action = "def", value = 120},
            },
        }
    end
    return nil
end

local function open_shop(kind)
    local spec = shop_spec(kind)
    if not spec then
        return false
    end
    overlay = {
        kind = "shop",
        id = kind,
        spec = spec,
        index = 1,
    }
    modal_note = ""
    return true
end

local function currency_label(currency)
    if currency == "gold" then
        return "金币"
    elseif currency == "exp" then
        return "经验"
    end
    return "钥匙"
end

local function can_afford(spec, option)
    if spec.currency == "gold" then
        return state.gold >= option.cost
    elseif spec.currency == "exp" then
        return state.exp >= option.cost
    elseif spec.currency == "keys" then
        return state[option.key] >= 1
    end
    return false
end

local function buy_shop(index)
    if not overlay or overlay.kind ~= "shop" then
        return "none"
    end
    local spec = overlay.spec
    local option = spec.options[index]
    if not option then
        return "none"
    end
    if not can_afford(spec, option) then
        modal_note = currency_label(spec.currency) .. "不足"
        audio_ops.sfx("denied")
        return "modal"
    end
    if spec.currency == "gold" then
        state.gold = state.gold - option.cost
    elseif spec.currency == "exp" then
        state.exp = state.exp - option.cost
    end
    if option.action == "hp" then
        state.hp = state.hp + option.value
        modal_note = "生命 +" .. option.value
    elseif option.action == "atk" then
        state.atk = state.atk + option.value
        modal_note = "攻击 +" .. option.value
    elseif option.action == "def" then
        state.def = state.def + option.value
        modal_note = "防御 +" .. option.value
    elseif option.action == "level" then
        state.lv = state.lv + option.value
        state.hp = state.hp + (option.bonus_hp or 0)
        state.atk = state.atk + (option.bonus_atk or 0)
        state.def = state.def + (option.bonus_def or 0)
        modal_note = "等级 +" .. option.value
    elseif option.action == "buy_y" then
        state.yk = state.yk + 1
        modal_note = "黄钥匙 +1"
    elseif option.action == "buy_b" then
        state.bk = state.bk + 1
        modal_note = "蓝钥匙 +1"
    elseif option.action == "buy_r" then
        state.rk = state.rk + 1
        modal_note = "红钥匙 +1"
    elseif option.action == "sell_y" then
        state.yk = state.yk - 1
        state.gold = state.gold + option.cost
        modal_note = "金币 +" .. option.cost
    elseif option.action == "sell_b" then
        state.bk = state.bk - 1
        state.gold = state.gold + option.cost
        modal_note = "金币 +" .. option.cost
    elseif option.action == "sell_r" then
        state.rk = state.rk - 1
        state.gold = state.gold + option.cost
        modal_note = "金币 +" .. option.cost
    end
    audio_ops.sfx("buy")
    if spec.one_time then
        local cell = spec.one_time
        set_cell(cell.floor, cell.row, cell.column, 0)
        message = modal_note
        modal_note = ""
        fast_ops.mark_dirty()
        return "close"
    end
    fast_ops.mark_dirty()
    return "modal"
end

local function grant_item(floor, row, column, tile)
    local special = tile == 30 or tile == 31 or tile == 32
        or tile == 33 or tile == 34 or tile == 35 or tile == 38
        or tile == 202 or tile == 203
    audio_ops.sfx(special and "treasure" or "pickup")
    set_cell(floor, row, column, 0)
    selected = nil
    local notice_text
    if tile == 6 then
        state.yk = state.yk + 1
        message = "得到一把黄钥匙。"
        notice_text = "得到一把 黄钥匙 ！"
    elseif tile == 7 then
        state.bk = state.bk + 1
        message = "得到一把蓝钥匙。"
        notice_text = "得到一把 蓝钥匙 ！"
    elseif tile == 8 then
        state.rk = state.rk + 1
        message = "得到一把红钥匙。"
        notice_text = "得到一把 红钥匙 ！"
    elseif tile == 9 then
        state.def = state.def + 3
        message = "蓝宝石：防御 +3。"
        notice_text = "得到一个蓝宝石 防御力加 3 ！"
    elseif tile == 10 then
        state.atk = state.atk + 3
        message = "红宝石：攻击 +3。"
        notice_text = "得到一个红宝石 攻击力加 3 ！"
    elseif tile == 11 then
        state.hp = state.hp + 200
        message = "小体力药水：生命 +200。"
        notice_text = "得到一个小血瓶 生命加 200 ！"
    elseif tile == 12 then
        state.hp = state.hp + 500
        message = "大体力药水：生命 +500。"
        notice_text = "得到一个大血瓶 生命加 500 ！"
    elseif tile == 30 then
        state.lv = state.lv + 1
        state.hp = state.hp + 1000
        state.atk = state.atk + 10
        state.def = state.def + 10
        message = "小飞羽：等级 +1，生命 +1000，攻防 +10。"
        notice_text = "得到 小飞羽 等级提升一级 ！"
    elseif tile == 31 then
        state.lv = state.lv + 3
        state.hp = state.hp + 3000
        state.atk = state.atk + 30
        state.def = state.def + 30
        message = "大飞羽：等级 +3，生命 +3000，攻防 +30。"
        notice_text = "得到 大飞羽 等级提升三级 ！"
    elseif tile == 32 then
        state.flags.cross = true
        start_info(
            TILE_NAMES[32],
            item_detail(32, floor, row, column)
        )
        persist()
        return true
    elseif tile == 33 then
        state.hp = state.hp * 2
        start_info(TILE_NAMES[33], item_detail(33, floor, row, column))
        persist()
        return true
    elseif tile == 34 then
        state.flags.emblem = true
        start_info(TILE_NAMES[34], item_detail(34, floor, row, column))
        persist()
        return true
    elseif tile == 35 then
        state.flags.compass = true
        start_info(TILE_NAMES[35], item_detail(35, floor, row, column))
        persist()
        return true
    elseif tile == 36 then
        state.yk = state.yk + 1
        state.bk = state.bk + 1
        state.rk = state.rk + 1
        message = "钥匙盒：三种钥匙各 +1。"
        notice_text = "得到 钥匙盒 各种钥匙数加 1 ！"
    elseif tile == 38 then
        state.flags.hammer = true
        start_info(TILE_NAMES[38], item_detail(38, floor, row, column))
        persist()
        return true
    elseif tile == 39 then
        state.gold = state.gold + 300
        message = "金块：金币 +300。"
        notice_text = "得到 金块 金币数加 300 ！"
    elseif tile == 71 then
        state.atk = state.atk + 10
        message = "铁剑：攻击 +10。"
        notice_text = "得到 铁剑 攻击加 10 ！"
    elseif tile == 72 then
        state.atk = state.atk + 40
        message = "钢剑：攻击 +40。"
        notice_text = "得到 钢剑 攻击加 40 ！"
    elseif tile == 73 then
        state.atk = state.atk + 70
        message = "青锋剑：攻击 +70。"
        notice_text = "得到 青锋剑 攻击加 70 ！"
    elseif tile == 74 then
        state.atk = state.atk + 110
        message = "圣光剑：攻击 +110。"
        notice_text = "得到 圣光剑 攻击加 110 ！"
    elseif tile == 75 then
        state.atk = state.atk + 150
        message = "星光神剑：攻击 +150。"
        notice_text = "得到 星光神剑 攻击加 150 ！"
    elseif tile == 76 then
        state.def = state.def + 10
        message = "铁盾：防御 +10。"
        notice_text = "得到 铁盾 防御加 10 ！"
    elseif tile == 77 then
        state.def = state.def + 30
        message = "钢盾：防御 +30。"
        notice_text = "得到 钢盾 防御加 30 ！"
    elseif tile == 78 then
        state.def = state.def + 85
        message = "黄金盾：防御 +85。"
        notice_text = "得到 黄金盾 防御加 85 ！"
    elseif tile == 79 then
        state.def = state.def + 120
        message = "星光盾：防御 +120。"
        notice_text = "得到 星光盾 防御加 120 ！"
    elseif tile == 80 then
        state.def = state.def + 190
        message = "光芒神盾：防御 +190。"
        notice_text = "得到 光芒神盾 防御加 190 ！"
    elseif tile == 202 then
        state.flags.fire = true
        message = "得到炎之灵杖。"
        notice_text = "得到 炎之灵杖 ！"
    elseif tile == 203 then
        state.flags.heart = true
        message = "得到心之灵杖。"
        notice_text = "得到 心之灵杖 ！"
    end
    persist()
    if notice_text then
        return show_item_notice(notice_text)
    end
    return false
end

local function talk_fairy0()
    if not state.flags.intro_done then
        start_dialogue("intro", function()
            state.flags.intro_done = true
                set_cell(0, 8, 5, 0)
            set_cell(0, 8, 4, 24)
            state.yk = state.yk + 1
            state.bk = state.bk + 1
            state.rk = state.rk + 1
            message = "仙子给了你黄、蓝、红钥匙各一把。"
            state.time = 0
            last_ms = current_ms()
        end)
        return true
    elseif state.flags.ice_pending and not state.flags.ice then
        start_dialogue("fairy_staff", function()
            state.flags.ice_pending = false
            state.flags.ice = true
            state.flags.hidden = true
            message = "获得冰之灵杖。隐藏篇章的条件已经满足。"
            show_item_notice("得到 冰之灵杖 ！")
        end)
        return true
    elseif state.flags.cross then
        local key = state.flags.ice and "fairy_cross_ice" or "fairy_cross_only"
        start_dialogue(key, function()
            state.hp = state.hp + math.floor(state.hp / 3)
            state.atk = state.atk + math.floor(state.atk / 3)
            state.def = state.def + math.floor(state.def / 3)
            state.flags.cross = false
            state.flags.cross_done = true
            set_cell(0, 8, 4, 0)
            set_cell(20, 7, 5, 13)
            message = "十字架的力量已融入身体，二十层出现了新楼梯。"
        end)
        return true
    end
    start_dialogue("fairy_wait")
    return true
end

local function talk_fairy22()
    if state.flags.gave_staves then
        return false
    end
    if all_staves() then
        start_dialogue("fairy_hub_finish", function()
            state.flags.gave_staves = true
            set_cell(22, 2, 6, 0)
            message = "封印已经解除。最后的通道在二十三层的石台之后。"
        end)
    else
        start_dialogue("fairy_hub_wait")
    end
    return true
end

local function talk_thief()
    if state.flags.thief == 0 then
        start_dialogue("thief_first", function()
            state.flags.thief = 1
            set_cell(2, 6, 1, 0)
            message = "二层通道上的石块被打开了。"
        end)
    elseif state.flags.thief == 1 and state.flags.hammer then
        start_dialogue("thief_repair", function()
            state.flags.thief = 2
            set_cell(18, 8, 5, 0)
            set_cell(18, 9, 5, 0)
            message = "十八层的隐藏路面已经修好。"
        end)
    else
        start_dialogue("thief_wait")
    end
    return true
end

local function talk_npc(tile, floor, row, column)
    if tile == 24 then
        if floor == 0 then
            return talk_fairy0()
        elseif floor == 22 then
            return talk_fairy22()
        end
        return false
    elseif tile == 25 then
        return talk_thief()
    elseif tile == 26 then
        if floor == 2 then
            start_dialogue("oldman2", function()
                state.atk = state.atk + 70
                set_cell(2, 10, 7, 0)
                message = "获得钢剑：攻击 +70。"
                show_item_notice("得到 钢剑 攻击加 70 ！")
            end)
        elseif floor == 5 then
            return open_shop("exp5")
        elseif floor == 13 then
            return open_shop("exp13")
        elseif floor == 15 then
            start_dialogue("oldman15", function()
                open_shop("sword15")
            end)
        elseif floor == 16 then
            start_dialogue("oldman16", function()
                state.flags.ice_pending = true
                set_cell(16, 4, 4, 0)
                message = "得到神秘宝物。把它交给序章的仙子吧。"
                show_item_notice("得到 神秘宝物 ！")
            end)
        else
            return false
        end
        return true
    elseif tile == 27 then
        if floor == 2 then
            start_dialogue("merchant2", function()
                state.def = state.def + 30
                set_cell(2, 10, 9, 0)
                message = "获得钢盾：防御 +30。"
                show_item_notice("得到 钢盾 防御加 30 ！")
            end)
        elseif floor == 5 then
            return open_shop("keybuy5")
        elseif floor == 12 then
            return open_shop("keysell12")
        elseif floor == 15 then
            start_dialogue("merchant15", function()
                open_shop("shield15")
            end)
        else
            return false
        end
        return true
    elseif tile == 28 then
        if state.flags.princess then
            return false
        end
        start_dialogue("princess", function()
            state.flags.princess = true
            set_cell(18, 4, 5, 0)
            set_cell(18, 10, 10, 13)
            message = "公主告诉你真相，十九层的楼梯出现了。"
        end)
        return true
    end
    return false
end

local function ending_pages(full_clear)
    local first
    if full_clear then
        first = "地下层的最后一声咆哮消失了。\n魔塔开始崩塌，公主终于得救了。"
    else
        first = "第二十一层的魔王倒下了。\n塔中的黑暗渐渐散去，公主终于得救了。"
    end
    return {
        first .. "\n\n魔塔化作了一堆石头……\n\n随后，勇士离开了这个国家。",
        "自此之后，再也没有人见过他的身影……\n\n究竟他是谁？\n究竟为何而来？\n\n至今依然是个谜。",
        "总之，任务完成了。\n这个国家又恢复了往日的和平景象……\n\n~ END ~",
    }
end

local function finish_game(full_clear)
    state.finished = true
    overlay = {
        kind = "ending",
        pages = ending_pages(full_clear),
        index = 1,
        full_clear = full_clear,
    }
    persist()
end

local function change_floor(target, marker)
    enter_floor(target, marker)
    message = "来到" .. floor_label(target) .. "。" .. floor_note(target)
    persist()
end

battle_ops.apply = function(context)
    local index = context.monster_index
    local monster = context.monster
    local floor = context.floor
    local row = context.row
    local column = context.column
    state.hp = math.max(1, context.hero_hp)
    state.gold = state.gold + monster.gold
    state.exp = state.exp + monster.exp
    set_cell(floor, row, column, 0)
    state.x = column
    state.y = row
    selected = nil
    local actual_loss = math.max(0, context.previous_hp - state.hp)
    message = "击败" .. monster.name
        .. "，损血 " .. actual_loss
        .. "，金币 +" .. monster.gold
        .. "，经验 +" .. monster.exp .. "。"
    if index == 31 or index == 32 then
        for boss_row = 1, 3 do
            for boss_column = 4, 6 do
                set_cell(floor, boss_row, boss_column, 0)
            end
        end
        persist()
        start_dialogue(
            index == 32 and "final_dragon" or "final_shadow",
            function()
                finish_game(true)
            end
        )
        return
    end
    if index == 13 and floor == 16 and row == 5 and column == 5 then
        state.flags.phase16 = true
        message = message .. " 塔中恶魔的气息变得更强了。"
    elseif index == 19 and floor == 19 and row == 6 and column == 5 then
        state.flags.phase19 = true
        persist()
        start_dialogue("boss19_post")
        return
    elseif index == 19 and floor == 21 and row == 1 and column == 5 then
        state.flags.phase21 = true
        state.flags.boss21_done = true
        state.x = 5
        state.y = 2
        if state.flags.hidden then
            set_cell(21, 1, 5, 13)
            set_cell(21, 2, 5, 98)
            set_cell(21, 6, 5, 0)
            persist()
            start_dialogue("boss21_post", function()
                message = "通往第二十二层的楼梯出现了。"
            end)
        else
            persist()
            start_dialogue("boss21_end", function()
                finish_game(false)
            end)
        end
        return
    end
    persist()
end

local function try_battle(floor, row, column, tile)
    local index = tile_monster_index(tile)
    if not index then
        return false
    end
    local loss, monster = battle_loss(index)
    if not loss then
        message = "无法战胜：" .. monster.name .. "。"
        audio_ops.burst("blocked")
        return false
    end
    if loss >= state.hp then
        message = "无法战胜：" .. monster.name
            .. "，预计损血 " .. loss .. "。"
        audio_ops.burst("blocked")
        return false
    end
    if settings and settings.auto_skip_battle then
        return battle_ops.auto_skip(
            floor,
            row,
            column,
            tile,
            index,
            monster
        )
    end
    return battle_ops.start(floor, row, column, tile, index, monster)
end

local function attempt_move(dx, dy)
    if not state or state.finished or overlay or screen ~= "game" then
        return "none"
    end
    tick_time()
    selected = nil
    local floor = state.floor
    local row = state.y + dy
    local column = state.x + dx
    if row < 0 or row >= GRID or column < 0 or column >= GRID then
        message = "前方无法通行。"
        audio_ops.burst("blocked")
        return "fast"
    end
    local tile = get_cell(floor, row, column)
    local monster_index = tile_monster_index(tile)
    if monster_index then
        if monster_index == 13 and floor == 16 and row == 5
            and column == 5 and not state.flags.boss16_seen then
            state.flags.boss16_seen = true
            start_dialogue("boss16_pre", function()
                try_battle(floor, row, column, tile)
            end)
            return "modal"
        end
        try_battle(floor, row, column, tile)
        if overlay then
            return "modal"
        end
        return "fast"
    end
    if tile == 0 or tile == 97 or tile == 98 or tile == 99 then
        state.x = column
        state.y = row
        selected = nil
        message = floor_note(floor)
        fast_ops.mark_dirty()
        return "fast"
    elseif tile == 2 or tile == 3 or tile == 4 then
        local key, label
        if tile == 2 then
            key, label = "yk", "黄门"
        elseif tile == 3 then
            key, label = "bk", "蓝门"
        else
            key, label = "rk", "红门"
        end
        if state[key] > 0 then
            state[key] = state[key] - 1
            set_cell(floor, row, column, 0)
            message = "消耗一把钥匙，打开了" .. label .. "。"
            audio_ops.sfx("door")
        else
            message = label .. "紧闭着，你还缺少对应的钥匙。"
            audio_ops.burst("blocked")
        end
        fast_ops.mark_dirty()
        return "fast"
    elseif tile == 5 then
        if floor == 24 and row == 6 and column == 5 then
            if all_staves() then
                local dragon = not state.flags.gave_staves
                state.flags.dragon = dragon
                for boss_row = 1, 3 do
                    for boss_column = 4, 6 do
                        local value = dragon
                            and (190 + (boss_row - 1) * 3 + (boss_column - 3))
                            or (180 + (boss_row - 1) * 3 + (boss_column - 3))
                        set_cell(26, boss_row, boss_column, value)
                    end
                end
                audio_ops.sfx("magic")
                change_floor(26, 97)
                return "page"
            end
            message = "石台毫无反应，似乎还缺少灵杖。"
        else
            message = "这块石头纹丝不动。"
        end
        audio_ops.burst("blocked")
        return "fast"
    elseif tile == 13 then
        local target
        if floor == 22 then
            if row == 5 and column == 0 then
                target = 23
            elseif row == 5 and column == 10 then
                target = 24
            elseif row == 10 and column == 5 then
                target = 25
            end
        elseif floor < 22 then
            target = floor + 1
        end
        if target then
            audio_ops.sfx("stairs_up")
            change_floor(target, 97)
            return "page"
        end
        message = "这道楼梯目前无法使用。"
        audio_ops.burst("blocked")
        return "fast"
    elseif tile == 14 then
        local target
        if floor >= 23 and floor <= 25 then
            target = 22
        elseif floor > 0 then
            target = floor - 1
        end
        if target then
            audio_ops.sfx("stairs_down")
            change_floor(target, 98)
            return "page"
        end
        message = "这里没有向下的路。"
        audio_ops.burst("blocked")
        return "fast"
    elseif tile == 22 then
        if floor == 3 then
            open_shop("gold3")
        elseif floor == 11 then
            open_shop("gold11")
        end
        return overlay and "modal" or "fast"
    elseif tile == 24 or tile == 25 or tile == 26
        or tile == 27 or tile == 28 then
        talk_npc(tile, floor, row, column)
        return overlay and "modal" or "fast"
    elseif tile == 115 then
        set_cell(floor, row, column, 0)
        message = "铁栅门被打开了。"
        audio_ops.sfx("gate")
        persist()
        return "fast"
    elseif tile == 119 then
        if not state.flags.rune then
            state.flags.rune = true
            audio_ops.sfx("magic")
            start_dialogue("oldman16_hint", function()
                set_cell(16, 4, 5, 0)
            end)
            persist()
            return "modal"
        end
        set_cell(floor, row, column, 0)
        audio_ops.sfx("gate")
        persist()
        return "fast"
    elseif tile == 129 then
        if not state.flags.boss19_seen then
            state.flags.boss19_seen = true
            audio_ops.sfx("magic")
            start_dialogue("boss19_pre", function()
                set_cell(19, 7, 5, 0)
            end)
            persist()
            return "modal"
        end
        set_cell(floor, row, column, 0)
        audio_ops.sfx("gate")
        persist()
        return "fast"
    elseif tile >= 6 and tile <= 12 then
        grant_item(floor, row, column, tile)
        return overlay and "modal" or "fast"
    elseif tile == 30 or tile == 31 or tile == 32 or tile == 33
        or tile == 34 or tile == 35 or tile == 36 or tile == 38
        or tile == 39 or (tile >= 71 and tile <= 80)
        or tile == 202 or tile == 203 then
        grant_item(floor, row, column, tile)
        return overlay and "modal" or "fast"
    elseif tile >= 181 and tile <= 199 then
        message = "必须从正面中央挑战地下层的首领。"
        audio_ops.burst("blocked")
        return "fast"
    end
    message = "前方无法通行。"
    audio_ops.burst("blocked")
    return "fast"
end

local layout
local draw_panel
local draw_retro_button
local draw_chevron
local draw_back_button
local draw_portrait
local draw_board

local function has_progress()
    return state ~= nil or saved_state ~= nil
end

local function progress_state()
    return state or saved_state
end

local function draw_home()
    gfx.clear(G.PAPER)
    local center = ui.W / 2
    gfx.text(
        center,
        ui.home_title_y,
        "魔  塔",
        ui.landscape and 68 or 72,
        true,
        G.INK,
        1,
        ui.W - 80
    )
    gfx.text(
        center,
        ui.home_subtitle_y,
        "Magic Tower",
        ui.landscape and 25 or 26,
        true,
        G.MUTED,
        1,
        ui.W - 100
    )
    local rule_w = ui.landscape and 260 or 220
    local rule_y = ui.home_subtitle_y
        + math.floor((ui.landscape and 25 or 26) * 0.55)
    gfx.line(
        center - rule_w,
        rule_y,
        center - 84,
        rule_y,
        2,
        G.LINE
    )
    gfx.line(
        center + 84,
        rule_y,
        center + rule_w,
        rule_y,
        2,
        G.LINE
    )
    local progress = progress_state()
    local card = ui.home_status
    local compact = ui.landscape
    local pad = 20
    draw_panel(card, G.SURFACE, G.INK, 12, 3)
    if progress then
        local floor_text = progress.finished
            and "已通关 · 魔塔的结局"
            or floor_label(progress.floor)
        gfx.text(
            card.x + pad,
            card.y + (compact and 10 or 14),
            floor_text,
            compact and 24 or 27,
            true,
            G.INK,
            0,
            card.w - 170
        )
        gfx.text(
            card.x + card.w - pad,
            card.y + (compact and 15 or 18),
            "胖老鼠 V1.12",
            compact and 14 or 15,
            true,
            G.MUTED,
            2,
            140
        )
        gfx.text(
            card.x + pad,
            card.y + (compact and 40 or 50),
            "等级 " .. progress.lv
            .. "   生命 " .. progress.hp
            .. "   用时 " .. format_time(progress.time),
            compact and 17 or 18,
            true,
            G.INK,
            0,
            card.w - pad * 2
        )
        local progress_text = "黄钥 " .. progress.yk
            .. " · 蓝钥 " .. progress.bk
            .. " · 红钥 " .. progress.rk
        if progress.flags.ice then
            progress_text = progress_text .. " · 冰之灵杖"
        end
        if progress.flags.gave_staves then
            progress_text = progress_text .. " · 封印已解"
        else
            progress_text = progress_text .. " · "
                .. (progress.flags.hidden and "隐藏线已开启" or "隐藏线未开启")
        end
        gfx.text(
            card.x + pad,
            card.y + (compact and 66 or 82),
            progress_text,
            compact and 15 or 16,
            false,
            G.MUTED,
            0,
            card.w - pad * 2
        )
    else
        gfx.text(
            card.x + pad,
            card.y + (compact and 12 or 16),
            "胖老鼠版 V1.12 完整复刻",
            compact and 24 or 27,
            true,
            G.INK,
            0,
            card.w - pad * 2
        )
        draw_text_block(
            "24 层剧情主线与 1 小时隐藏篇章。\n"
                .. "十字架、三根灵杖和地下层的秘密都藏在塔中。",
            card.x + pad,
            card.y + (compact and 44 or 54),
            compact and 16 or 17,
            false,
            G.MUTED,
            card.w - pad * 2,
            compact and 2 or 3,
            4
        )
    end
    local progress_exists = progress ~= nil
    local finished = progress_exists and progress.finished
    local primary_label
    if progress_exists and not finished then
        primary_label = "继续游戏"
    elseif finished then
        primary_label = "再玩游戏"
    else
        primary_label = "开始游戏"
    end
    draw_retro_button(ui.home_primary, primary_label, "primary")
    draw_retro_button(
        ui.home_secondary,
        progress_exists and "重新开始" or "经典规则",
        "plain"
    )
    draw_retro_button(ui.home_help, "游戏说明", "plain")
    draw_retro_button(ui.home_settings, "设置", "plain")
end

local function draw_help()
    gfx.clear(G.PAPER)
    draw_back_button(ui.help_back)
    gfx.text(94, 18, "经典魔塔规则", 34, true, G.INK, 0)
    for index, item in ipairs(HELP_CARDS) do
        local region = ui.help_cards[index]
        draw_panel(region, G.PAPER, G.INK, 10, 3)
        local badge = box(region.x + 14, region.y + 14, 44, 44)
        draw_panel(badge, G.INK, nil, 11)
        gfx.text(
            badge.x + badge.w / 2,
            badge.y + 9,
            tostring(index),
            22,
            true,
            G.PAPER,
            1
        )
        gfx.text(
            region.x + 70,
            region.y + 16,
            item.title,
            28,
            true,
            G.INK,
            0,
            region.w - 86
        )
        draw_text_block(
            item.body,
            region.x + 18,
            region.y + 68,
            19,
            false,
            G.MUTED,
            region.w - 36,
            ui.landscape and 5 or 4,
            4
        )
    end
end

local function draw_settings()
    gfx.clear(G.PAPER)
    draw_back_button(ui.settings_back)
    gfx.text(112, 18, "设置", 36, true, G.INK, 0)
    gfx.text(
        112,
        60,
        "偏好自动保存 · 不影响游戏进度",
        16,
        true,
        G.MUTED,
        0,
        ui.W - 150
    )

    local function draw_toggle(region, on)
        draw_panel(region, G.PAPER, G.INK, 8, 3)
        local half = math.floor((region.w - 6) / 2)
        local selected_x = on
            and (region.x + region.w - 3 - half)
            or (region.x + 3)
        draw_panel(
            box(selected_x, region.y + 3, half, region.h - 6),
            G.INK,
            nil,
            5
        )
        local left_center = region.x + 3 + math.floor(half / 2)
        local right_center = region.x + region.w - 3 - math.floor(half / 2)
        gfx.text(
            left_center,
            region.y + 12,
            "关",
            17,
            true,
            on and G.MUTED or G.PAPER,
            1
        )
        gfx.text(
            right_center,
            region.y + 12,
            "开",
            17,
            true,
            on and G.PAPER or G.MUTED,
            1
        )
    end

    local function draw_speed(region, label, selected)
        draw_panel(
            region,
            selected and G.INK or G.PAPER,
            G.INK,
            8,
            3
        )
        gfx.text(
            region.x + region.w / 2,
            region.y + 12,
            label,
            16,
            true,
            selected and G.PAPER or G.MUTED,
            1,
            region.w - 10
        )
    end

    local function draw_refresh_row(region)
        local label_x = region.x + 22
        gfx.text(
            label_x,
            ui.settings_refresh[1].y + 10,
            "清残影间隔",
            20,
            true,
            G.INK,
            0,
            ui.settings_refresh[1].x - label_x - 10
        )
        for index, value in ipairs(settings_ops.refresh_values) do
            draw_speed(
                ui.settings_refresh[index],
                tostring(value) .. "步",
                settings.full_refresh_steps == value
            )
        end
    end

    local function draw_audio_feedback(region)
        local half = math.floor((region.w - 28 - 12) / 2)
        local second_x = region.x + 14 + half + 12
        gfx.text(
            region.x + 22,
            region.y + 14,
            "背景音乐",
            23,
            true,
            G.INK,
            0,
            half - 126
        )
        draw_toggle(ui.settings_bgm, settings.bgm)
        gfx.text(
            second_x + 10,
            region.y + 14,
            "应用音效",
            23,
            true,
            G.INK,
            0,
            half - 126
        )
        draw_toggle(ui.settings_sound, settings.sound)
        gfx.text(
            region.x + 22,
            region.y + 58,
            "仅首页播放，进入游戏后停止",
            16,
            false,
            G.MUTED,
            0,
            half - 16
        )
        gfx.text(
            second_x + 10,
            region.y + 58,
            "门、楼梯、拾取、战斗",
            16,
            false,
            G.MUTED,
            0,
            half - 16
        )
        gfx.text(
            region.x + 22,
            region.y + 84,
            "仅控制应用的 sys.beep，不等于系统全局静音。",
            15,
            false,
            G.MUTED,
            0,
            region.w - 44
        )
        draw_refresh_row(region)
    end

    if ui.landscape then
        local battle = ui.settings_battle
        gfx.text(
            battle.x + 22,
            battle.y + 14,
            "自动跳过战斗",
            24,
            true,
            G.INK,
            0,
            battle.w - 190
        )
        draw_toggle(ui.settings_auto, settings.auto_skip_battle)
        gfx.text(
            battle.x + 22,
            battle.y + 58,
            "关闭：撞怪进入逐回合战斗，可随时手动跳过。",
            16,
            false,
            G.MUTED,
            0,
            battle.w - 44
        )
        gfx.text(
            battle.x + 22,
            battle.y + 84,
            "开启：不拉起战斗画面，直接显示合并结算；首领剧情不跳过。",
            16,
            false,
            G.MUTED,
            0,
            battle.w - 44
        )
        gfx.line(
            battle.x + 18,
            battle.y + 112,
            battle.x + battle.w - 18,
            battle.y + 112,
            2,
            G.LINE
        )
        gfx.text(battle.x + 22, battle.y + 140, "战斗节奏", 24, true, G.INK, 0)
        draw_speed(
            ui.settings_speed[1],
            "标准节奏",
            settings.battle_speed ~= "fast"
        )
        draw_speed(
            ui.settings_speed[2],
            "快速节奏",
            settings.battle_speed == "fast"
        )
        gfx.text(
            battle.x + 22,
            battle.y + 184,
            "仅自动跳过关闭时生效；战斗画面里的“跳过战斗”始终保留。",
            16,
            false,
            G.MUTED,
            0,
            battle.w - 44
        )
        gfx.text(
            battle.x + 22,
            battle.y + 210,
            "快速节奏会缩短每回合停顿，不改变伤害、会心与结算公式。",
            16,
            false,
            G.MUTED,
            0,
            battle.w - 44
        )

        local interface = ui.settings_interface
        gfx.text(
            interface.x + 22,
            interface.y + 16,
            "显示操作手势提示",
            24,
            true,
            G.INK,
            0,
            interface.w - 190
        )
        draw_toggle(ui.settings_hint, settings.gesture_hint)
        gfx.text(
            interface.x + 22,
            interface.y + 58,
            "在提示区底部显示“滑动单步 / 双击寻路”。",
            16,
            false,
            G.MUTED,
            0,
            interface.w - 44
        )
        gfx.text(
            interface.x + 22,
            interface.y + 84,
            "关闭后保留更多空间给怪物数值与预计损血。",
            16,
            false,
            G.MUTED,
            0,
            interface.w - 44
        )
        gfx.line(
            interface.x + 18,
            interface.y + 120,
            interface.x + interface.w - 18,
            interface.y + 120,
            2,
            G.LINE
        )
        gfx.text(
            interface.x + 22,
            interface.y + 142,
            "拾取物品时弹窗提示",
            24,
            true,
            G.INK,
            0,
            interface.w - 190
        )
        draw_toggle(ui.settings_item_popup, settings.item_popup)
        gfx.text(
            interface.x + 22,
            interface.y + 184,
            "钥匙、宝石、装备等拾取物是否弹出“获得”提示。",
            16,
            false,
            G.MUTED,
            0,
            interface.w - 44
        )
        gfx.text(
            interface.x + 22,
            interface.y + 210,
            "关闭后只在提示区显示；特殊宝物说明仍保留。",
            16,
            false,
            G.MUTED,
            0,
            interface.w - 44
        )

        draw_audio_feedback(ui.settings_feedback)

        local result = ui.settings_result_card
        gfx.text(
            result.x + 22,
            result.y + 16,
            "自动跳过时显示结算",
            24,
            true,
            G.INK,
            0,
            result.w - 190
        )
        draw_toggle(ui.settings_result, settings.auto_skip_result)
        gfx.text(
            result.x + 22,
            result.y + 58,
            "开启：自动跳过战斗后仍显示合并结算卡，确认后继续。",
            16,
            false,
            G.MUTED,
            0,
            result.w - 44
        )
        gfx.text(
            result.x + 22,
            result.y + 84,
            "关闭：直接回到地图，只在提示区显示战斗胜负与收获。",
            16,
            false,
            G.MUTED,
            0,
            result.w - 44
        )
        gfx.text(
            result.x + 22,
            result.y + 110,
            "仅在“自动跳过战斗”开启时生效。",
            16,
            false,
            G.MUTED,
            0,
            result.w - 44
        )

        draw_panel(ui.settings_note, G.SURFACE, G.LINE, 10, 2)
        gfx.text(
            ui.settings_note.x + 22,
            ui.settings_note.y + 20,
            "设置独立保存",
            19,
            true,
            G.INK,
            0
        )
        gfx.text(
            ui.settings_note.x + 22,
            ui.settings_note.y + 52,
            "自动跳过、结算、节奏、音乐、音效、提示与全刷间隔独立保存。",
            15,
            false,
            G.MUTED,
            0,
            ui.settings_note.w - 44
        )
        gfx.text(
            ui.settings_note.x + 22,
            ui.settings_note.y + 82,
            "重新开始和通关重玩都不会改回默认值。",
            15,
            false,
            G.MUTED,
            0,
            ui.settings_note.w - 44
        )
        gfx.text(
            ui.settings_note.x + 22,
            ui.settings_note.y + 116,
            settings_status ~= ""
                and settings_status
                or "所有修改会立即生效并自动保存。",
            15,
            true,
            G.INK,
            0,
            ui.settings_note.w - 44
        )
    else
        local battle = ui.settings_battle
        gfx.text(
            34,
            battle.y - 34,
            "战 斗",
            20,
            true,
            G.INK,
            0
        )
        gfx.text(
            battle.x + 22,
            battle.y + 16,
            "自动跳过战斗",
            24,
            true,
            G.INK,
            0,
            battle.w - 190
        )
        draw_toggle(ui.settings_auto, settings.auto_skip_battle)
        gfx.text(
            battle.x + 22,
            battle.y + 58,
            "关闭：撞怪进入逐回合战斗，可随时手动跳过。",
            16,
            false,
            G.MUTED,
            0,
            battle.w - 44
        )
        gfx.text(
            battle.x + 22,
            battle.y + 84,
            "开启：不拉起战斗画面，直接显示合并结算；首领剧情不跳过。",
            16,
            false,
            G.MUTED,
            0,
            battle.w - 44
        )
        gfx.line(
            battle.x + 18,
            battle.y + 112,
            battle.x + battle.w - 18,
            battle.y + 112,
            2,
            G.LINE
        )
        gfx.text(battle.x + 22, battle.y + 140, "战斗节奏", 24, true, G.INK, 0)
        draw_speed(
            ui.settings_speed[1],
            "标准节奏",
            settings.battle_speed ~= "fast"
        )
        draw_speed(
            ui.settings_speed[2],
            "快速节奏",
            settings.battle_speed == "fast"
        )
        gfx.text(
            battle.x + 22,
            battle.y + 184,
            "仅在自动跳过关闭时生效；战斗画面里的“跳过战斗”始终保留。",
            16,
            false,
            G.MUTED,
            0,
            battle.w - 44
        )
        gfx.text(
            battle.x + 22,
            battle.y + 210,
            "快速节奏会缩短每回合停顿，不改变伤害、会心与结算公式。",
            16,
            false,
            G.MUTED,
            0,
            battle.w - 44
        )

        local feedback = ui.settings_feedback
        gfx.text(
            34,
            feedback.y - 34,
            "反 馈",
            20,
            true,
            G.INK,
            0
        )
        draw_audio_feedback(feedback)

        local interface = ui.settings_interface
        gfx.text(
            34,
            interface.y - 30,
            "界 面",
            20,
            true,
            G.INK,
            0
        )
        gfx.text(
            interface.x + 22,
            interface.y + 16,
            "显示操作手势提示",
            24,
            true,
            G.INK,
            0,
            interface.w - 190
        )
        draw_toggle(ui.settings_hint, settings.gesture_hint)
        gfx.text(
            interface.x + 22,
            interface.y + 58,
            "在提示区底部显示“滑动单步 / 双击寻路”。",
            16,
            false,
            G.MUTED,
            0,
            interface.w - 44
        )
        gfx.text(
            interface.x + 22,
            interface.y + 84,
            "关闭后保留更多空间给怪物数值与预计损血。",
            16,
            false,
            G.MUTED,
            0,
            interface.w - 44
        )
        gfx.line(
            interface.x + 18,
            interface.y + 120,
            interface.x + interface.w - 18,
            interface.y + 120,
            2,
            G.LINE
        )
        gfx.text(
            interface.x + 22,
            interface.y + 142,
            "拾取物品时弹窗提示",
            24,
            true,
            G.INK,
            0,
            interface.w - 190
        )
        draw_toggle(ui.settings_item_popup, settings.item_popup)
        gfx.text(
            interface.x + 22,
            interface.y + 184,
            "钥匙、宝石、装备等拾取物是否弹出“获得”提示。",
            16,
            false,
            G.MUTED,
            0,
            interface.w - 44
        )
        gfx.text(
            interface.x + 22,
            interface.y + 210,
            "关闭后只在提示区显示；特殊宝物说明仍保留。",
            16,
            false,
            G.MUTED,
            0,
            interface.w - 44
        )

        local result = ui.settings_result_card
        gfx.text(
            34,
            result.y - 32,
            "结 算",
            20,
            true,
            G.INK,
            0
        )
        gfx.text(
            result.x + 22,
            result.y + 16,
            "自动跳过时显示结算",
            24,
            true,
            G.INK,
            0,
            result.w - 190
        )
        draw_toggle(ui.settings_result, settings.auto_skip_result)
        gfx.text(
            result.x + 22,
            result.y + 58,
            "关闭后不弹合并结算，直接回到地图，只在提示区显示结果。",
            16,
            false,
            G.MUTED,
            0,
            result.w - 44
        )
        gfx.text(
            result.x + 22,
            result.y + 82,
            "仅在“自动跳过战斗”开启时生效。",
            16,
            false,
            G.MUTED,
            0,
            result.w - 44
        )

        draw_panel(ui.settings_note, G.SURFACE, G.LINE, 10, 2)
        gfx.text(
            ui.settings_note.x + 22,
            ui.settings_note.y + 12,
            "设置独立保存",
            19,
            true,
            G.INK,
            0
        )
        gfx.text(
            ui.settings_note.x + 22,
            ui.settings_note.y + 40,
            "自动跳过、结算、节奏、音乐、音效、提示与全刷间隔独立保存。",
            15,
            false,
            G.INK,
            0,
            ui.settings_note.w - 44
        )
        gfx.text(
            ui.settings_note.x + 22,
            ui.settings_note.y + 68,
            settings_status ~= ""
                and settings_status
                or "重新开始和通关重玩都不会改回默认值。",
            15,
            false,
            G.MUTED,
            0,
            ui.settings_note.w - 44
        )
    end
end

local function draw_stat_cards()
    draw_panel(ui.hud, G.PAPER, G.INK, 9, 3)
    draw_panel(ui.floor_pill, G.INK, nil, 7)
    gfx.text(
        ui.floor_pill.x + ui.floor_pill.w / 2,
        ui.floor_pill.y + 6,
        floor_label(state.floor),
        20,
        true,
        G.PAPER,
        1,
        ui.floor_pill.w - 8
    )
    gfx.text(
        ui.hud.x + ui.hud.w - 14,
        ui.hud.y + 10,
        "用时 " .. format_time(state.time),
        17,
        true,
        G.INK,
        2,
        180
    )
    local labels = {"等级", "生命", "金币", "攻击", "防御", "经验"}
    local values = {
        tostring(state.lv),
        tostring(state.hp),
        tostring(state.gold),
        tostring(state.atk),
        tostring(state.def),
        tostring(state.exp),
    }
    for index = 1, 6 do
        local region = ui.stats[index]
        local value_size = ui.landscape and 22 or 24
        while value_size > 15
            and text_width(values[index], value_size, true) > region.w - 8 do
            value_size = value_size - 1
        end
        draw_panel(region, G.SURFACE, G.INK, 5, 2)
        gfx.text(
            region.x + region.w / 2,
            region.y + 9,
            labels[index],
            13,
            true,
            G.MUTED,
            1,
            region.w - 8
        )
        gfx.text(
            region.x + region.w / 2,
            region.y + 30,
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
    local hidden = state.flags.gave_staves and "封印已解"
        or (state.flags.hidden and "隐藏线开启" or "隐藏线未开启")
    local labels = {
        "黄钥匙 " .. state.yk,
        "蓝钥匙 " .. state.bk,
        "红钥匙 " .. state.rk,
        hidden,
    }
    for index = 1, 4 do
        local region = ui.key_cells[index]
        local highlight = index == 4
        local key_size = ui.landscape and 13 or 16
        draw_panel(
            region,
            highlight and G.PAPER or G.SURFACE,
            highlight and G.LINE or G.INK,
            5,
            2
        )
        gfx.text(
            region.x + region.w / 2,
            region.y + math.floor((region.h - key_size * 1.15) / 2),
            labels[index],
            key_size,
            true,
            highlight and G.MUTED or G.INK,
            1,
            region.w - 10
        )
    end
end

local function draw_inspector()
    local region = ui.inspector
    draw_panel(region, G.PAPER, G.INK, 10, 3)
    gfx.text(
        region.x + 18,
        region.y + 12,
        "当前提示",
        14,
        true,
        G.MUTED,
        0,
        region.w - 36
    )
    local title, detail, monster, loss
    if selected then
        local tile = active_cells[index_of(selected.row, selected.column)] or 0
        local monster_index = tile_monster_index(tile)
        if monster_index and state.flags.emblem then
            monster = get_monster(monster_index)
            loss = battle_loss(monster_index)
            title = monster.name
            detail = loss
                and "预计损血按无会心的保守值计算；会心可减少实际损血。"
                or "当前攻击不足以破防，无法战胜。"
        else
            title, detail = describe_tile(
                tile,
                state.floor,
                selected.row,
                selected.column
            )
        end
    else
        title = floor_label(state.floor)
        if fast_ops.walk_moving then
            detail = fast_ops.walk_msg
                or "自动寻路中，请稍候…"
        else
            detail = message ~= "" and message or floor_note(state.floor)
        end
    end
    gfx.text(
        region.x + 18,
        region.y + 36,
        title,
        28,
        true,
        G.INK,
        0,
        region.w - 150
    )
    if monster then
        local can_win = loss and loss < state.hp
        local pill = box(
            region.x + region.w - 112,
            region.y + 24,
            94,
            34
        )
        draw_panel(pill, G.INK, nil, 6)
        gfx.text(
            pill.x + pill.w / 2,
            pill.y + 6,
            can_win and "可战胜" or "无法战胜",
            16,
            true,
            G.PAPER,
            1,
            pill.w - 8
        )
    end
    gfx.line(
        region.x + 16,
        region.y + 76,
        region.x + region.w - 16,
        region.y + 76,
        2,
        G.INK
    )
    local footer_y = region.y + region.h - 62
    local content_bottom
    if monster and loss then
        local gap = 6
        local stat_w = math.floor((region.w - 32 - gap * 3) / 4)
        local stats = {
            {"生命", tostring(monster.hp)},
            {"攻击", tostring(monster.atk)},
            {"防御", tostring(monster.def)},
            {"预计损血", loss and tostring(loss) or "无法"},
        }
        for index, item in ipairs(stats) do
            local stat_x = region.x + 16 + (index - 1) * (stat_w + gap)
            local stat_region = box(stat_x, region.y + 90, stat_w, 62)
            draw_panel(stat_region, G.SURFACE, G.INK, 5, 2)
            gfx.text(
                stat_region.x + stat_region.w / 2,
                stat_region.y + 8,
                item[1],
                13,
                true,
                G.MUTED,
                1,
                stat_region.w - 8
            )
            gfx.text(
                stat_region.x + stat_region.w / 2,
                stat_region.y + 31,
                item[2],
                22,
                true,
                G.INK,
                1,
                stat_region.w - 8
            )
        end
        content_bottom = math.max(
            region.y + 152,
            draw_text_block(
                detail,
                region.x + 18,
                region.y + 166,
                16,
                false,
                G.MUTED,
                region.w - 36,
                ui.landscape and 4 or 3,
                4
            )
        )
    else
        content_bottom = draw_text_block(
            detail,
            region.x + 18,
            region.y + 88,
            21,
            false,
            G.INK,
            region.w - 36,
            ui.landscape and 5 or 4,
            5
        )
    end
    local previous = ui.inspector_content_region
    local current = box(
        region.x - 4,
        region.y + 28,
        region.w + 8,
        math.min(content_bottom + 6, footer_y - 14)
            - (region.y + 28)
    )
    ui.inspector_content_region = current
    ui.inspector_flush = current
    if previous
        and previous.x == current.x
        and previous.y == current.y
        and previous.w == current.w
        and previous.h > current.h then
        ui.inspector_flush = previous
    end
    gfx.line(
        region.x + 16,
        footer_y - 13,
        region.x + region.w - 16,
        footer_y - 13,
        2,
        G.INK
    )
    if settings.gesture_hint then
        local swipe_x = region.x + 18
        local swipe_y = footer_y + 25
        gfx.line(swipe_x, swipe_y, swipe_x + 34, swipe_y, 4, G.INK)
        gfx.line(
            swipe_x + 27,
            swipe_y - 8,
            swipe_x + 35,
            swipe_y,
            4,
            G.INK
        )
        gfx.line(
            swipe_x + 27,
            swipe_y + 8,
            swipe_x + 35,
            swipe_y,
            4,
            G.INK
        )
        gfx.text(
            swipe_x + 45,
            swipe_y - 15,
            "滑动一步 · 双击瞬移",
            15,
            true,
            G.INK,
            0,
            region.w - 300
        )
        gfx.text(
            swipe_x + 45,
            swipe_y + 8,
            "点地面逐格走 · 其他查看",
            14,
            false,
            G.MUTED,
            0,
            region.w - 300
        )
    end
    draw_retro_button(
        ui.utility_buttons[1],
        "图鉴",
        state.flags.emblem and "plain" or "disabled"
    )
    draw_retro_button(
        ui.utility_buttons[2],
        "楼层",
        state.flags.compass and "plain" or "disabled"
    )
end

local function draw_game()
    gfx.clear(G.PAPER)
    draw_stat_cards()
    draw_key_strip()
    draw_board()
    draw_inspector()
end

local function draw_modal_frame(region)
    gfx.fill(
        region.x + 8,
        region.y + 8,
        region.w,
        region.h,
        G.LINE
    )
    draw_panel(region, G.PAPER, G.INK, 12, 4)
end

local function draw_modal_buttons(left_label, right_label)
    draw_retro_button(ui.modal_secondary, left_label, "plain")
    draw_retro_button(ui.modal_primary, right_label, "primary")
end

local function draw_dialogue_overlay()
    if overlay.fullscreen then
        gfx.fill(0, 0, ui.W, ui.H, G.PAPER)
        local page = overlay.pages[overlay.index]
        local size = 30
        local gap = 14
        local paragraph_gap = 10
        local column = ui.landscape
            and math.min(880, ui.W - 200)
            or (ui.W - 120)
        local x = math.floor((ui.W - column) / 2)
        local step = math.floor(size * 1.15) + gap
        local blocks = {}
        local total = 0
        local rest = page.text
        while true do
            local newline = rest:find("\n", 1, true)
            local paragraph = newline
                and rest:sub(1, newline - 1)
                or rest
            local lines = wrap_lines(
                "　　" .. paragraph,
                size,
                false,
                column
            )
            blocks[#blocks + 1] = lines
            total = total + #lines * step
            if not newline then
                break
            end
            rest = rest:sub(newline + 1)
            total = total + paragraph_gap
        end
        local y = math.max(52, math.floor((ui.H - total) / 2) - 18)
        for index, lines in ipairs(blocks) do
            for _, line in ipairs(lines) do
                gfx.text(x, y, line, size, false, G.INK, 0, column)
                y = y + step
            end
            if index < #blocks then
                y = y + paragraph_gap
            end
        end
        gfx.text(
            ui.W / 2,
            ui.H - 54,
            "轻点继续 · 左键跳过",
            16,
            true,
            G.MUTED,
            1
        )
        return
    end
    local modal = ui.modal
    draw_modal_frame(modal)
    local page = overlay.pages[overlay.index]
    local speaker = SPEAKERS[page.speaker] or SPEAKERS.o
    draw_portrait(
        modal.x + 66,
        modal.y + 64,
        82,
        speaker[2]
    )
    gfx.text(
        modal.x + 124,
        modal.y + 34,
        speaker[1],
        28,
        true,
        G.INK,
        0,
        modal.w - 250
    )
    gfx.text(
        modal.x + modal.w - 30,
        modal.y + 38,
        tostring(overlay.index) .. " / " .. tostring(#overlay.pages),
        18,
        true,
        G.MUTED,
        2
    )
    gfx.line(
        modal.x + 28,
        modal.y + 116,
        modal.x + modal.w - 28,
        modal.y + 116,
        2,
        G.LINE
    )
    local body_y = modal.y + 134
    local body_bottom = ui.modal_primary.y - 16
    local max_lines = math.max(
        3,
        math.floor((body_bottom - body_y) / 35)
    )
    draw_text_block(
        page.text,
        modal.x + 34,
        body_y,
        26,
        false,
        G.INK,
        modal.w - 68,
        max_lines,
        5
    )
    draw_modal_buttons(
        "跳过",
        overlay.index < #overlay.pages and "继续" or "结束"
    )
end

local function draw_info_overlay()
    local modal = ui.modal
    draw_modal_frame(modal)
    gfx.text(
        modal.x + 32,
        modal.y + 26,
        overlay.title or "提示",
        32,
        true,
        G.INK,
        0,
        modal.w - 64
    )
    gfx.line(
        modal.x + 28,
        modal.y + 82,
        modal.x + modal.w - 28,
        modal.y + 82,
        2,
        G.LINE
    )
    draw_text_block(
        overlay.body or "",
        modal.x + 34,
        modal.y + 104,
        24,
        false,
        G.INK,
        modal.w - 68,
        10,
        6
    )
    draw_retro_button(ui.modal_close, "知道了", "primary")
end

local function draw_shop_overlay()
    local modal = ui.modal
    local spec = overlay.spec
    draw_modal_frame(modal)
    gfx.text(
        modal.x + 28,
        modal.y + 20,
        spec.title,
        31,
        true,
        G.INK,
        0,
        modal.w - 56
    )
    gfx.text(
        modal.x + 28,
        modal.y + 62,
        spec.subtitle or "",
        18,
        true,
        G.MUTED,
        0,
        modal.w - 56
    )
    local balance = spec.currency == "gold"
        and ("金币 " .. state.gold)
        or (spec.currency == "exp"
            and ("经验 " .. state.exp)
            or ("黄 " .. state.yk .. " / 蓝 " .. state.bk .. " / 红 " .. state.rk))
    gfx.text(
        modal.x + modal.w - 28,
        modal.y + 36,
        balance,
        22,
        true,
        G.INK,
        2
    )
    gfx.line(
        modal.x + 26,
        modal.y + 94,
        modal.x + modal.w - 26,
        modal.y + 94,
        2,
        G.LINE
    )
    for index, region in ipairs(ui.shop_options) do
        local option = spec.options[index]
        local affordable = can_afford(spec, option)
        draw_panel(
            region,
            affordable and G.SURFACE or G.PAPER,
            affordable and G.INK or G.LINE,
            6,
            2
        )
        gfx.text(
            region.x + 16,
            region.y + 10,
            option.label,
            23,
            true,
            affordable and G.INK or G.MUTED,
            0,
            region.w - 130
        )
        local cost_text = spec.currency == "keys"
            and ("+" .. option.cost .. " 金币")
            or (option.cost .. " " .. currency_label(spec.currency))
        gfx.text(
            region.x + region.w - 16,
            region.y + 12,
            cost_text,
            20,
            true,
            affordable and G.INK or G.MUTED,
            2
        )
        if option.detail then
            gfx.text(
                region.x + 16,
                region.y + 48,
                option.detail,
                17,
                false,
                affordable and G.MUTED or G.LINE,
                0,
                region.w - 32
            )
        end
    end
    if modal_note ~= "" then
        gfx.text(
            modal.x + modal.w / 2,
            ui.shop_leave.y - 38,
            modal_note,
            21,
            true,
            G.INK,
            1,
            modal.w - 56
        )
    end
    draw_retro_button(ui.shop_leave, "离开", "plain")
end

local function draw_confirm_overlay()
    local modal = ui.modal
    draw_modal_frame(modal)
    gfx.text(
        modal.x + modal.w / 2,
        modal.y + 32,
        overlay.title,
        31,
        true,
        G.INK,
        1,
        modal.w - 50
    )
    draw_text_block(
        overlay.body,
        modal.x + 30,
        modal.y + 100,
        22,
        false,
        G.INK,
        modal.w - 60,
        5,
        6
    )
    draw_modal_buttons("取消", "确定")
end

local function draw_menu_overlay()
    local modal = ui.modal
    draw_modal_frame(modal)
    gfx.text(
        modal.x + modal.w / 2,
        modal.y + 24,
        "游戏菜单",
        32,
        true,
        G.INK,
        1,
        modal.w - 60
    )
    gfx.line(
        modal.x + 28,
        modal.y + 78,
        modal.x + modal.w - 28,
        modal.y + 78,
        2,
        G.LINE
    )
    draw_retro_button(ui.menu_buttons[1], "保存游戏", "primary")
    draw_retro_button(ui.menu_buttons[2], "加载游戏", "plain")
    draw_retro_button(ui.menu_buttons[3], "游戏说明", "plain")
    draw_retro_button(ui.menu_buttons[4], "返回首页", "plain")
    gfx.text(
        modal.x + modal.w / 2,
        modal.y + 258,
        "当前进度自动保存 · 存档 1/2 手动保存",
        16,
        true,
        G.MUTED,
        1,
        modal.w - 60
    )
end

fast_ops.draw_saves = function()
    local modal = ui.modal
    draw_modal_frame(modal)
    local saving = overlay.mode == "save"
    gfx.text(
        modal.x + modal.w / 2,
        modal.y + 18,
        saving and "保存游戏" or "加载游戏",
        30,
        true,
        G.INK,
        1,
        modal.w - 60
    )
    gfx.text(
        modal.x + modal.w / 2,
        modal.y + 56,
        saving
            and "当前进度自动保存；选择存档 1/2 保存当前进度"
            or "当前进度直接继续；选择存档 1/2 载入为当前进度",
        16,
        true,
        G.MUTED,
        1,
        modal.w - 60
    )
    gfx.line(
        modal.x + 20,
        ui.save_divider_y,
        modal.x + modal.w - 20,
        ui.save_divider_y,
        2,
        G.LINE
    )
    gfx.text(
        modal.x + 36,
        ui.save_heading_y,
        "存档",
        18,
        true,
        G.INK,
        0,
        modal.w - 220
    )
    gfx.text(
        modal.x + modal.w - 36,
        ui.save_heading_y + 2,
        "手动保存",
        15,
        true,
        G.MUTED,
        2,
        160
    )
    for slot = 1, 3 do
        local region = ui.save_slots[slot]
        local data = overlay.slots[slot]
        local usable = saving and slot > 1
            or (not saving and data ~= nil)
        draw_panel(region, G.PAPER, usable and G.INK or G.LINE, 8, 2)
        local title = slot == 1
            and "当前进度"
            or ("存档 " .. (slot - 1))
        gfx.text(
            region.x + 16,
            region.y + 8,
            title,
            22,
            true,
            data and G.INK or G.MUTED,
            0,
            slot == 1 and region.w - 150 or region.w - 32
        )
        if slot == 1 then
            gfx.text(
                region.x + region.w - 16,
                region.y + 12,
                "自动保存",
                15,
                true,
                G.MUTED,
                2,
                130
            )
        end
        if data then
            local position = data.finished and "已通关"
                or floor_label(data.floor)
            gfx.text(
                region.x + 16,
                region.y + 38,
                position
                    .. " · 坐标(" .. (data.x + 1) .. ","
                    .. (data.y + 1) .. ") · 用时 "
                    .. format_time(data.time),
                18,
                true,
                G.INK,
                0,
                region.w - 32
            )
            gfx.text(
                region.x + 16,
                region.y + 65,
                "等级 " .. data.lv
                    .. " · 生命 " .. data.hp
                    .. " · 攻击 " .. data.atk
                    .. " · 防御 " .. data.def,
                18,
                false,
                G.INK,
                0,
                region.w - 32
            )
            gfx.text(
                region.x + 16,
                region.y + 91,
                "金币 " .. data.gold
                    .. " · 经验 " .. data.exp
                    .. " · 黄钥 " .. data.yk
                    .. " 蓝钥 " .. data.bk
                    .. " 红钥 " .. data.rk,
                16,
                false,
                G.MUTED,
                0,
                region.w - 32
            )
        else
            gfx.text(
                region.x + 16,
                region.y + 46,
                slot == 1 and "尚无进度" or "尚无存档",
                21,
                true,
                G.MUTED,
                0,
                region.w - 32
            )
            gfx.text(
                region.x + 16,
                region.y + 82,
                saving
                    and (slot == 1
                        and "自动保存会在游玩时更新当前进度"
                        or "点击将当前进度保存到此存档")
                    or (slot == 1
                        and "还没有可以继续的进度"
                        or "此存档还没有进度"),
                16,
                false,
                G.MUTED,
                0,
                region.w - 32
            )
        end
    end
    if overlay.note and overlay.note ~= "" then
        gfx.text(
            modal.x + modal.w / 2,
            modal.y + modal.h - 104,
            overlay.note,
            17,
            true,
            G.INK,
            1,
            modal.w - 60
        )
    end
    draw_retro_button(ui.saves_close, "返回", "plain")
end

local function draw_list_buttons()
    draw_retro_button(ui.list_close, "返回", "plain")
    draw_retro_button(
        ui.list_prev,
        "上一页",
        overlay.page > 1 and "plain" or "disabled"
    )
    draw_retro_button(
        ui.list_next,
        "下一页",
        overlay.page < ui.list_total_pages and "plain" or "disabled"
    )
end

local function draw_bestiary_overlay()
    local modal = ui.modal
    draw_modal_frame(modal)
    gfx.text(
        modal.x + 26,
        modal.y + 22,
        "怪物图鉴 · " .. floor_label(state.floor),
        30,
        true,
        G.INK,
        0,
        modal.w - 160
    )
    gfx.text(
        modal.x + modal.w - 28,
        modal.y + 30,
        tostring(overlay.page) .. " / " .. tostring(ui.list_total_pages),
        19,
        true,
        G.MUTED,
        2
    )
    for _, row in ipairs(ui.list_rows) do
        local monster = get_monster(row.monster)
        local loss = battle_loss(row.monster)
        local region = row.box
        draw_panel(region, G.SURFACE, G.LINE, 5, 2)
        gfx.text(
            region.x + 14,
            region.y + 8,
            monster.name,
            22,
            true,
            G.INK,
            0,
            region.w - 28
        )
        local stats = "生命 " .. monster.hp
            .. "  攻击 " .. monster.atk
            .. "  防御 " .. monster.def
            .. " · 金币 " .. monster.gold
            .. " 经验 " .. monster.exp
        gfx.text(
            region.x + 14,
            region.y + 39,
            stats,
            17,
            false,
            G.MUTED,
            0,
            region.w - 28
        )
        gfx.text(
            region.x + region.w - 14,
            region.y + 12,
            loss and ("预计损血 " .. loss) or "无法战胜",
            17,
            true,
            G.INK,
            2
        )
    end
    draw_list_buttons()
end

local function draw_jump_overlay()
    local modal = ui.modal
    draw_modal_frame(modal)
    gfx.text(
        modal.x + 26,
        modal.y + 22,
        "风之罗盘 · 楼层传送",
        30,
        true,
        G.INK,
        0,
        modal.w - 150
    )
    gfx.text(
        modal.x + modal.w - 28,
        modal.y + 30,
        tostring(overlay.page) .. " / " .. tostring(ui.list_total_pages),
        19,
        true,
        G.MUTED,
        2
    )
    for _, item in ipairs(ui.jump_cells) do
        draw_retro_button(item.box, jump_label(item.floor), "plain")
    end
    draw_list_buttons()
end

local function draw_ending_overlay()
    local modal = ui.modal
    draw_panel(modal, G.PAPER, G.INK, 12, 4)
    gfx.text(
        modal.x + modal.w / 2,
        modal.y + 28,
        overlay.page and "~ 魔塔结局 ~" or "~ 魔塔结局 ~",
        36,
        true,
        G.INK,
        1,
        modal.w - 60
    )
    local content = overlay.pages[overlay.index]
    local body_y = modal.y + 112
    local body_bottom = ui.modal_secondary.y - 92
    local font_size = ui.landscape and 28 or 30
    local line_step = math.floor(font_size * 1.15) + 10
    local max_lines = math.max(
        4,
        math.floor((body_bottom - body_y) / line_step)
    )
    draw_text_block(
        content,
        modal.x + 47,
        body_y,
        font_size,
        true,
        G.INK,
        modal.w - 94,
        max_lines,
        10
    )
    local summary = "通关用时 " .. format_time(state.time)
        .. "　等级 " .. state.lv
        .. "　生命 " .. state.hp
        .. "\n攻击 " .. state.atk
        .. "　防御 " .. state.def
        .. "　金币 " .. state.gold
        .. "　经验 " .. state.exp
    draw_text_block(
        summary,
        modal.x + 47,
        ui.modal_secondary.y - 76,
        20,
        false,
        G.MUTED,
        modal.w - 94,
        2,
        4
    )
    draw_modal_buttons(
        "返回",
        overlay.index < #overlay.pages and "继续" or "再启一程"
    )
end

local battle_ui = {}

battle_ui.notice = function()
    local modal = ui.modal
    draw_modal_frame(modal)
    gfx.text(
        modal.x + modal.w / 2,
        modal.y + 20,
        "获  得",
        22,
        true,
        G.MUTED,
        1,
        modal.w - 60
    )
    gfx.line(
        modal.x + 28,
        modal.y + 58,
        modal.x + modal.w - 28,
        modal.y + 58,
        2,
        G.LINE
    )
    draw_text_block(
        overlay.text or "",
        modal.x + 30,
        modal.y + 76,
        29,
        true,
        G.INK,
        modal.w - 60,
        2,
        8
    )
    if overlay.detail and overlay.detail ~= "" then
        gfx.text(
            modal.x + modal.w / 2,
            ui.modal_close.y - 31,
            overlay.detail,
            18,
            false,
            G.MUTED,
            1,
            modal.w - 60
        )
    end
    draw_retro_button(ui.modal_close, "确定", "primary")
end

battle_ui.chest = function(region)
    draw_panel(region, G.SURFACE, G.INK, 8, 3)
    local mid_y = region.y + math.floor(region.h * 0.52)
    gfx.fill(region.x + 10, mid_y - 7, region.w - 20, 8, G.INK)
    gfx.line(
        region.x + 10,
        region.y + math.floor(region.h * 0.32),
        region.x + region.w - 10,
        region.y + math.floor(region.h * 0.32),
        3,
        G.INK
    )
    gfx.fill(
        region.x + math.floor(region.w / 2) - 14,
        mid_y - 19,
        28,
        34,
        G.INK
    )
    gfx.fill(
        region.x + math.floor(region.w / 2) - 8,
        mid_y - 10,
        16,
        20,
        G.PAPER
    )
    gfx.circle(
        region.x + math.floor(region.w / 2),
        mid_y + 2,
        4,
        G.INK
    )
end

battle_ui.avatar = function(cx, cy, is_hero, monster)
    draw_portrait(cx, cy, 102, is_hero and "hero" or "monster")
    if not is_hero and monster then
        local badge = FAMILY_BADGE[monster.family] or "怪"
        gfx.circle(cx + 31, cy + 31, 18, G.PAPER)
        gfx.ring(cx + 13, cy + 13, 36, 36, 18, 2, G.INK)
        gfx.text(cx + 31, cy + 20, badge, 20, true, G.INK, 1)
    end
end

battle_ui.card = function(
    region,
    title,
    hp,
    atk,
    def,
    is_hero,
    monster,
    badge_text
)
    draw_panel(region, G.PAPER, G.INK, 12, 4)
    gfx.text(
        region.x + region.w / 2,
        region.y + 13,
        title,
        26,
        true,
        G.INK,
        1,
        region.w - 92
    )
    if badge_text then
        local badge = box(region.x + region.w - 74, region.y + 9, 58, 34)
        draw_panel(badge, G.INK, G.INK, 6, 2)
        gfx.text(
            badge.x + badge.w / 2,
            badge.y + 5,
            badge_text,
            19,
            true,
            G.PAPER,
            1,
            badge.w - 6
        )
    end
    battle_ui.avatar(
        region.x + region.w / 2,
        region.y + 92,
        is_hero,
        monster
    )
    local stats = {
        {"生命", tostring(hp)},
        {"攻击", tostring(atk)},
        {"防御", tostring(def)},
    }
    local gap = 6
    local tile_w = math.floor((region.w - 36 - gap * 2) / 3)
    for index, row in ipairs(stats) do
        local tile_x = region.x + 18 + (index - 1) * (tile_w + gap)
        local tile = box(tile_x, region.y + 258, tile_w, 86)
        local value_size = 22
        while value_size > 16
            and text_width(row[2], value_size, true) > tile.w - 8 do
            value_size = value_size - 1
        end
        draw_panel(tile, G.SURFACE, G.INK, 6, 2)
        gfx.text(
            tile.x + tile.w / 2,
            tile.y + 12,
            row[1],
            13,
            true,
            G.MUTED,
            1,
            tile.w - 8
        )
        gfx.text(
            tile.x + tile.w / 2,
            tile.y + 46,
            row[2],
            value_size,
            true,
            G.INK,
            1,
            tile.w - 8
        )
    end
end

battle_ui.draw = function()
    local modal = ui.modal
    local phase = overlay.phase
    draw_modal_frame(modal)
    if phase == "victory" then
        gfx.text(
            modal.x + modal.w / 2,
            modal.y + 20,
            "战  斗  胜  利",
            34,
            true,
            G.INK,
            1,
            modal.w - 60
        )
        gfx.line(
            modal.x + 28,
            modal.y + 68,
            modal.x + modal.w - 28,
            modal.y + 68,
            2,
            G.LINE
        )
        battle_ui.chest(ui.battle_chest)
        gfx.text(
            modal.x + modal.w / 2,
            ui.battle_chest.y + ui.battle_chest.h + 16,
            "战斗胜利",
            ui.landscape and 42 or 38,
            true,
            G.INK,
            1,
            modal.w - 60
        )
        gfx.text(
            modal.x + modal.w / 2,
            ui.battle_chest.y + ui.battle_chest.h + 70,
            "击败 " .. overlay.monster.name
                .. "　勇者生命 " .. tostring(overlay.hero_hp),
            22,
            true,
            G.MUTED,
            1,
            modal.w - 60
        )
        draw_retro_button(ui.modal_primary, "继续", "primary")
    elseif phase == "reward" then
        gfx.text(
            modal.x + modal.w / 2,
            modal.y + 21,
            "战  利  品",
            34,
            true,
            G.INK,
            1,
            modal.w - 60
        )
        gfx.line(
            modal.x + 28,
            modal.y + 68,
            modal.x + modal.w - 28,
            modal.y + 68,
            2,
            G.LINE
        )
        local center_x = modal.x + modal.w / 2
        local coin_y = modal.y + 136
        gfx.circle(center_x, coin_y, 44, G.SURFACE)
        gfx.ring(center_x - 44, coin_y - 44, 88, 88, 44, 3, G.INK)
        gfx.text(center_x, coin_y - 27, "金", 42, true, G.INK, 1)
        gfx.text(
            center_x,
            modal.y + 202,
            "得到金币数 " .. overlay.monster.gold
                .. "  经验值 " .. overlay.monster.exp .. " ！",
            ui.landscape and 32 or 27,
            true,
            G.INK,
            1,
            modal.w - 52
        )
        gfx.text(
            center_x,
            modal.y + 258,
            "击败 " .. overlay.monster.name
                .. "　损血 " .. math.max(
                    0,
                    overlay.previous_hp - overlay.hero_hp
                ),
            21,
            true,
            G.MUTED,
            1,
            modal.w - 60
        )
        draw_retro_button(ui.modal_primary, "收下", "primary")
    elseif phase == "defeat" then
        gfx.text(
            modal.x + modal.w / 2,
            modal.y + 24,
            "战  败",
            40,
            true,
            G.INK,
            1,
            modal.w - 60
        )
        gfx.text(
            modal.x + modal.w / 2,
            modal.y + 122,
            "这场战斗超出了勇者当前的实力。",
            24,
            true,
            G.MUTED,
            1,
            modal.w - 60
        )
        draw_retro_button(ui.modal_primary, "返回", "primary")
    else
        local monster = overlay.monster
        gfx.text(
            modal.x + 26,
            modal.y + 24,
            "第 " .. tostring(overlay.round) .. " 回合",
            20,
            true,
            G.MUTED,
            0,
            180
        )
        gfx.text(
            modal.x + modal.w / 2,
            modal.y + 18,
            "战  斗",
            30,
            true,
            G.INK,
            1,
            modal.w - 420
        )
        gfx.text(
            modal.x + modal.w - 26,
            modal.y + 24,
            overlay.phase == "monster" and "怪物反击" or "勇士攻击",
            20,
            true,
            G.MUTED,
            2,
            180
        )
        gfx.line(
            modal.x + 26,
            modal.y + 64,
            modal.x + modal.w - 26,
            modal.y + 64,
            2,
            G.LINE
        )
        local monster_badge
        local hero_badge
        if overlay.last_target == "monster" then
            monster_badge = "-" .. tostring(overlay.last_damage or 0)
        elseif overlay.last_target == "hero" then
            hero_badge = "-" .. tostring(overlay.last_damage or 0)
        end
        battle_ui.card(
            ui.battle_cards[1],
            monster.name,
            overlay.monster_hp,
            monster.atk,
            monster.def,
            false,
            monster,
            monster_badge
        )
        battle_ui.card(
            ui.battle_cards[2],
            "勇  士",
            overlay.hero_hp,
            overlay.hero_atk,
            overlay.hero_def,
            true,
            nil,
            hero_badge
        )
        local center_x = modal.x + modal.w / 2
        local vs_y = ui.battle_cards[1].y + 82
        gfx.text(
            center_x,
            vs_y,
            "VS",
            ui.landscape and 72 or 56,
            true,
            G.INK,
            1
        )
        gfx.text(
            center_x,
            vs_y + (ui.landscape and 90 or 72),
            overlay.phase == "monster" and "反击" or "先攻",
            20,
            true,
            G.MUTED,
            1,
            116
        )
        draw_panel(ui.battle_log, G.SURFACE, G.INK, 8, 2)
        gfx.text(
            modal.x + modal.w / 2,
            ui.battle_log.y + 12,
            overlay.last_event or "",
            21,
            true,
            G.INK,
            1,
            ui.battle_log.w - 24
        )
        draw_retro_button(ui.battle_skip, "跳过战斗", "primary")
    end
end

battle_ui.result = function()
    local modal = ui.modal
    draw_modal_frame(modal)
    gfx.text(
        modal.x + modal.w / 2,
        modal.y + 20,
        "战  斗  结  果",
        32,
        true,
        G.INK,
        1,
        modal.w - 60
    )
    gfx.line(
        modal.x + 28,
        modal.y + 68,
        modal.x + modal.w - 28,
        modal.y + 68,
        2,
        G.LINE
    )
    gfx.text(
        modal.x + 30,
        modal.y + 88,
        "击败 " .. overlay.monster.name,
        24,
        true,
        G.INK,
        0,
        modal.w - 60
    )
    local loss = math.max(0, overlay.previous_hp - overlay.hero_hp)
    local items = {
        {"生命损失", tostring(loss)},
        {"金币", "+" .. tostring(overlay.monster.gold)},
        {"经验", "+" .. tostring(overlay.monster.exp)},
        {"勇者生命", tostring(overlay.hero_hp)},
    }
    local gap = 8
    local cell_w = math.floor((modal.w - 60 - gap * 3) / 4)
    for index, item in ipairs(items) do
        local cell = box(
            modal.x + 30 + (index - 1) * (cell_w + gap),
            modal.y + 126,
            cell_w,
            76
        )
        draw_panel(cell, G.SURFACE, G.INK, 6, 2)
        gfx.text(
            cell.x + cell.w / 2,
            cell.y + 12,
            item[1],
            13,
            true,
            G.MUTED,
            1,
            cell.w - 8
        )
        gfx.text(
            cell.x + cell.w / 2,
            cell.y + 40,
            item[2],
            23,
            true,
            G.INK,
            1,
            cell.w - 8
        )
    end
    draw_text_block(
        "已按当前属性、会心概率与特殊伤害直接结算。\n"
            .. "确认后才会清除怪物、移动并触发后续剧情。",
        modal.x + 30,
        modal.y + 222,
        18,
        false,
        G.MUTED,
        modal.w - 60,
        3,
        5
    )
    draw_retro_button(ui.modal_close, "确定", "primary")
end

local function draw_overlay()
    if overlay.kind == "dialogue" then
        draw_dialogue_overlay()
    elseif overlay.kind == "info" then
        draw_info_overlay()
    elseif overlay.kind == "notice" then
        battle_ui.notice()
    elseif overlay.kind == "battle" then
        battle_ui.draw()
    elseif overlay.kind == "battle_result" then
        battle_ui.result()
    elseif overlay.kind == "shop" then
        draw_shop_overlay()
    elseif overlay.kind == "confirm" then
        draw_confirm_overlay()
    elseif overlay.kind == "menu" then
        draw_menu_overlay()
    elseif overlay.kind == "saves" then
        fast_ops.draw_saves()
    elseif overlay.kind == "bestiary" then
        draw_bestiary_overlay()
    elseif overlay.kind == "jump" then
        draw_jump_overlay()
    elseif overlay.kind == "ending" then
        draw_ending_overlay()
    end
end

local function draw_current()
    layout()
    if screen == "home" then
        draw_home()
    elseif screen == "settings" then
        draw_settings()
    elseif screen == "help" then
        draw_help()
    else
        draw_game()
    end
    if overlay and screen ~= "help" then
        draw_overlay()
    end
end

local function layout_home()
    if ui.landscape then
        local center = ui.W / 2
        local top = math.floor((ui.H - 537) / 2)
        ui.home_title_y = top
        ui.home_subtitle_y = top + 86
        local status_y = ui.home_subtitle_y + 53
        ui.home_status = box(center - 310, status_y, 620, 108)
        local primary_y = status_y + 138
        ui.home_primary = box(center - 230, primary_y, 460, 64)
        local secondary_y = primary_y + 78
        ui.home_secondary = box(center - 230, secondary_y, 460, 54)
        local help_y = secondary_y + 64
        ui.home_help = box(center - 230, help_y, 460, 54)
        ui.home_settings = box(center - 230, help_y + 64, 460, 54)
    else
        local top = math.floor((ui.H - 639) / 2)
        ui.home_title_y = top
        ui.home_subtitle_y = top + 91
        local status_y = ui.home_subtitle_y + 62
        ui.home_status = box(28, status_y, ui.W - 56, 126)
        local primary_y = status_y + 168
        ui.home_primary = box(54, primary_y, ui.W - 108, 80)
        local secondary_y = primary_y + 98
        ui.home_secondary = box(54, secondary_y, ui.W - 108, 64)
        local help_y = secondary_y + 78
        ui.home_help = box(54, help_y, ui.W - 108, 64)
        ui.home_settings = box(54, help_y + 78, ui.W - 108, 64)
    end
end

local function layout_settings()
    ui.settings_back = box(28, 24, 64, 54)
    if ui.landscape then
        local left_x = 28
        local gap_x = 20
        local column_w = math.floor((ui.W - left_x * 2 - gap_x) / 2)
        local right_x = left_x + column_w + gap_x
        ui.settings_battle = box(left_x, 100, column_w, 270)
        ui.settings_interface = box(left_x, 386, column_w, 276)
        ui.settings_feedback = box(right_x, 100, column_w, 188)
        ui.settings_result_card = box(right_x, 304, column_w, 174)
        ui.settings_note = box(right_x, 494, column_w, 168)
        local battle = ui.settings_battle
        ui.settings_auto = box(
            battle.x + battle.w - 148,
            battle.y + 12,
            130,
            44
        )
        ui.settings_speed = {}
        local speed_x = battle.x + battle.w - 282
        for index = 1, 2 do
            ui.settings_speed[index] = box(
                speed_x + (index - 1) * 132,
                battle.y + 130,
                132,
                44
            )
        end
        ui.settings_hint = box(
            ui.settings_interface.x + ui.settings_interface.w - 148,
            ui.settings_interface.y + 12,
            130,
            44
        )
        ui.settings_item_popup = box(
            ui.settings_interface.x + ui.settings_interface.w - 148,
            ui.settings_interface.y + 134,
            130,
            44
        )
        ui.settings_result = box(
            ui.settings_result_card.x + ui.settings_result_card.w - 148,
            ui.settings_result_card.y + 12,
            130,
            44
        )
    else
        ui.settings_battle = box(28, 140, ui.W - 56, 250)
        ui.settings_feedback = box(28, 440, ui.W - 56, 160)
        ui.settings_interface = box(28, 638, ui.W - 56, 242)
        ui.settings_result_card = box(28, 920, ui.W - 56, 132)
        ui.settings_note = box(28, 1066, ui.W - 56, 106)
        local right = ui.W - 28 - 18
        ui.settings_auto = box(
            right - 130,
            ui.settings_battle.y + 8,
            130,
            44
        )
        ui.settings_speed = {}
        local speed_x = right - 260
        for index = 1, 2 do
            ui.settings_speed[index] = box(
                speed_x + (index - 1) * 130,
                ui.settings_battle.y + 122,
                130,
                44
            )
        end
        ui.settings_hint = box(
            right - 130,
            ui.settings_interface.y + 12,
            130,
            44
        )
        ui.settings_item_popup = box(
            right - 130,
            ui.settings_interface.y + 134,
            130,
            44
        )
        ui.settings_result = box(
            right - 130,
            ui.settings_result_card.y + 8,
            130,
            44
        )
    end
    local feedback = ui.settings_feedback
    local audio_gap = 12
    local audio_half = math.floor((feedback.w - 28 - audio_gap) / 2)
    local toggle_w = 112
    ui.settings_bgm = box(
        feedback.x + 14 + audio_half - toggle_w,
        feedback.y + (ui.landscape and 12 or 8),
        toggle_w,
        44
    )
    ui.settings_sound = box(
        feedback.x + 14 + audio_half + audio_gap + audio_half - toggle_w,
        feedback.y + (ui.landscape and 12 or 8),
        toggle_w,
        44
    )
    ui.settings_refresh = {}
    local refresh_w = 76
    local refresh_gap = 6
    local count = #settings_ops.refresh_values
    local refresh_x = feedback.x + feedback.w - 14
        - count * refresh_w
        - (count - 1) * refresh_gap
    local refresh_y = feedback.y + (ui.landscape and 136 or 108)
    for index = 1, count do
        ui.settings_refresh[index] = box(
            refresh_x + (index - 1) * (refresh_w + refresh_gap),
            refresh_y,
            refresh_w,
            44
        )
    end
end

local function layout_help()
    ui.help_back = box(20, 14, 62, 54)
    ui.help_cards = {}
    if ui.landscape then
        local gap_x = 16
        local gap_y = 12
        local x = 24
        local top = 88
        local width = math.floor((ui.W - x * 2 - gap_x) / 2)
        local rows = 3
        local height = math.floor(
            (ui.H - top - 26 - gap_y * (rows - 1)) / rows
        )
        for index = 1, #HELP_CARDS do
            local slot = index - 1
            local column = slot % 2
            local row = math.floor(slot / 2)
            ui.help_cards[index] = box(
                x + column * (width + gap_x),
                top + row * (height + gap_y),
                width,
                height
            )
        end
    else
        local x = 22
        local top = 94
        local gap = 10
        local width = ui.W - x * 2
        local height = math.floor(
            (ui.H - top - 30 - gap * (#HELP_CARDS - 1)) / #HELP_CARDS
        )
        for index = 1, #HELP_CARDS do
            ui.help_cards[index] = box(
                x,
                top + (index - 1) * (height + gap),
                width,
                height
            )
        end
    end
end

local function layout_game()
    if ui.landscape then
        local board_x = ui.W - 12 - BOARD_SIZE
        local left_w = board_x - 24
        ui.hud = box(12, 12, left_w, 156)
        ui.board = box(board_x, 13, BOARD_SIZE, BOARD_SIZE)
        ui.inspector = box(12, 178, left_w, 494)
    else
        ui.hud = box(12, 12, ui.W - 24, 156)
        ui.board = box(
            math.floor((ui.W - BOARD_SIZE) / 2),
            178,
            BOARD_SIZE,
            BOARD_SIZE
        )
        ui.inspector = box(12, 846, ui.W - 24, 324)
    end
    ui.floor_pill = box(ui.hud.x + 9, ui.hud.y + 7, 96, 32)
    local stat_gap = 4
    local stat_w = math.floor(
        (ui.hud.w - 20 - stat_gap * 5) / 6
    )
    ui.stats = {}
    for index = 1, 6 do
        ui.stats[index] = box(
            ui.hud.x + 10 + (index - 1) * (stat_w + stat_gap),
            ui.hud.y + 47,
            stat_w,
            61
        )
    end
    ui.keys = box(
        ui.hud.x + 10,
        ui.hud.y + 114,
        ui.hud.w - 20,
        34
    )
    ui.key_cells = {}
    local key_gap = 6
    local key_w = math.floor(
        (ui.keys.w - key_gap * 3) / 4
    )
    for index = 1, 4 do
        ui.key_cells[index] = box(
            ui.keys.x + (index - 1) * (key_w + key_gap),
            ui.keys.y,
            key_w,
            ui.keys.h
        )
    end
    local button_w = ui.landscape and 92 or 106
    local footer_y = ui.inspector.y + ui.inspector.h - 62
    ui.utility_buttons = {
        box(
            ui.inspector.x + ui.inspector.w - 16 - button_w * 2 - 8,
            footer_y,
            button_w,
            46
        ),
        box(
            ui.inspector.x + ui.inspector.w - 16 - button_w,
            footer_y,
            button_w,
            46
        ),
    }
    ui.board_region = box(
        ui.board.x - 6,
        ui.board.y - 6,
        ui.board.w + 12,
        ui.board.h + 12
    )
    ui.hud_region = box(
        ui.hud.x - 4,
        ui.hud.y - 4,
        ui.hud.w + 8,
        ui.hud.h + 8
    )
    ui.inspector_region = box(
        ui.inspector.x - 4,
        ui.inspector.y - 4,
        ui.inspector.w + 8,
        ui.inspector.h + 8
    )
    ui.hud_top_region = box(
        ui.hud.x - 4,
        ui.hud.y - 4,
        ui.hud.w + 8,
        114
    )
    ui.keys_region = box(
        ui.hud.x - 4,
        ui.keys.y - 4,
        ui.hud.w + 8,
        ui.keys.h + 8
    )
    ui.clock_region = box(
        ui.hud.x + ui.hud.w - 204,
        ui.hud.y + 4,
        200,
        40
    )
    ui.utility_region = box(
        ui.utility_buttons[1].x - 4,
        ui.utility_buttons[1].y - 4,
        (ui.utility_buttons[2].x + ui.utility_buttons[2].w)
            - ui.utility_buttons[1].x + 8,
        ui.utility_buttons[1].h + 8
    )
end

local function centered_modal(width, height)
    return box(
        math.floor((ui.W - width) / 2),
        math.floor((ui.H - height) / 2),
        width,
        height
    )
end

local function modal_buttons(modal, left_label, right_label)
    local button_h = 58
    local button_w = math.floor((modal.w - 76) / 2)
    local y = modal.y + modal.h - button_h - 22
    ui.modal_secondary = box(
        modal.x + 26,
        y,
        button_w,
        button_h
    )
    ui.modal_primary = box(
        modal.x + modal.w - 26 - button_w,
        y,
        button_w,
        button_h
    )
end

local function layout_overlay()
    if not overlay then
        return
    end
    local kind = overlay.kind
    if kind == "notice" then
        local width = ui.landscape and math.min(540, ui.W - 100)
            or (ui.W - 90)
        local height = ui.landscape and 220 or 232
        ui.modal = centered_modal(width, height)
        ui.modal_close = box(
            ui.modal.x + math.floor((ui.modal.w - 220) / 2),
            ui.modal.y + ui.modal.h - 68,
            220,
            56
        )
    elseif kind == "battle_result" then
        local width = ui.landscape and math.min(620, ui.W - 100)
            or (ui.W - 40)
        local height = ui.landscape and 390 or 460
        ui.modal = centered_modal(width, height)
        ui.modal_close = box(
            ui.modal.x + math.floor((ui.modal.w - 260) / 2),
            ui.modal.y + ui.modal.h - 76,
            260,
            56
        )
    elseif kind == "battle" then
        local terminal = overlay.phase == "victory"
            or overlay.phase == "reward"
            or overlay.phase == "defeat"
        local width
        local height
        if terminal then
            width = ui.landscape and math.min(620, ui.W - 100)
                or (ui.W - 60)
            height = ui.landscape and 400 or 430
        else
            width = ui.landscape and math.min(860, ui.W - 60)
                or (ui.W - 20)
            height = ui.landscape and math.min(590, ui.H - 40)
                or math.min(640, ui.H - 70)
        end
        ui.modal = centered_modal(width, height)
        local cards_top = ui.modal.y + 80
        local footer_top = ui.modal.y + ui.modal.h - 64
        local log_h = 50
        local log_y = footer_top - log_h - 12
        local cards_bottom = log_y - 12
        local center_reserve = ui.landscape and 200 or 120
        local card_w = math.min(
            300,
            math.floor((ui.modal.w - 48 - center_reserve) / 2)
        )
        local card_h = math.max(250, cards_bottom - cards_top)
        ui.battle_cards = {
            box(
                ui.modal.x + 24,
                cards_top,
                card_w,
                card_h
            ),
            box(
                ui.modal.x + ui.modal.w - 24 - card_w,
                cards_top,
                card_w,
                card_h
            ),
        }
        ui.battle_log = box(
            ui.modal.x + 24,
            log_y,
            ui.modal.w - 48,
            log_h
        )
        ui.battle_skip = box(
            ui.modal.x + math.floor((ui.modal.w - 240) / 2),
            footer_top + 2,
            240,
            52
        )
        local button_w = math.min(280, ui.modal.w - 90)
        ui.modal_primary = box(
            ui.modal.x + math.floor((ui.modal.w - button_w) / 2),
            footer_top,
            button_w,
            58
        )
        ui.battle_chest = box(
            ui.modal.x + math.floor((ui.modal.w - 180) / 2),
            ui.modal.y + 96,
            180,
            128
        )
    elseif kind == "dialogue" then
        if overlay.fullscreen then
            ui.modal = box(0, 0, ui.W, ui.H)
            ui.modal_secondary = nil
            ui.modal_primary = nil
        else
            local width = ui.landscape and math.min(860, ui.W - 100)
                or (ui.W - 40)
            local height = ui.landscape and math.min(600, ui.H - 80)
                or 620
            ui.modal = centered_modal(width, height)
            modal_buttons(ui.modal, "返回标题", "继续")
        end
    elseif kind == "info" then
        local width = ui.landscape and math.min(800, ui.W - 100)
            or (ui.W - 40)
        local height = ui.landscape and 440 or 470
        ui.modal = centered_modal(width, height)
        ui.modal_close = box(
            ui.modal.x + 30,
            ui.modal.y + ui.modal.h - 78,
            ui.modal.w - 60,
            56
        )
    elseif kind == "confirm" then
        local width = math.min(560, ui.W - 60)
        local height = 340
        ui.modal = centered_modal(width, height)
        modal_buttons(ui.modal, "取消", "确定")
    elseif kind == "menu" then
        local width = math.min(560, ui.W - 60)
        local height = 310
        ui.modal = centered_modal(width, height)
        local gap = 14
        local button_w = math.floor((ui.modal.w - 52 - gap) / 2)
        local top = ui.modal.y + 100
        ui.menu_buttons = {
            box(ui.modal.x + 26, top, button_w, 64),
            box(
                ui.modal.x + ui.modal.w - 26 - button_w,
                top,
                button_w,
                64
            ),
            box(ui.modal.x + 26, top + 78, button_w, 64),
            box(
                ui.modal.x + ui.modal.w - 26 - button_w,
                top + 78,
                button_w,
                64
            ),
        }
    elseif kind == "saves" then
        local width = ui.landscape
            and math.min(1000, ui.W - 60)
            or math.min(640, ui.W - 40)
        local height = ui.landscape and 660 or 700
        ui.modal = centered_modal(width, height)
        ui.save_slots = {}
        local card_h = ui.landscape and 128 or 136
        local top = ui.modal.y + 88
        ui.save_slots[1] = box(
            ui.modal.x + 20,
            top,
            ui.modal.w - 40,
            card_h
        )
        local divider_y = top + card_h + (ui.landscape and 12 or 14)
        ui.save_divider_y = divider_y
        ui.save_heading_y = divider_y + (ui.landscape and 6 or 8)
        local saves_top = divider_y + (ui.landscape and 32 or 38)
        local gap = ui.landscape and 8 or 10
        ui.save_slots[2] = box(
            ui.modal.x + 20,
            saves_top,
            ui.modal.w - 40,
            card_h
        )
        ui.save_slots[3] = box(
            ui.modal.x + 20,
            saves_top + card_h + gap,
            ui.modal.w - 40,
            card_h
        )
        ui.saves_close = box(
            ui.modal.x + math.floor((ui.modal.w - 220) / 2),
            ui.modal.y + ui.modal.h - 74,
            220,
            54
        )
    elseif kind == "shop" then
        local width = ui.landscape and math.min(780, ui.W - 100)
            or (ui.W - 40)
        local height = ui.landscape and math.min(610, ui.H - 72)
            or 660
        ui.modal = centered_modal(width, height)
        ui.shop_options = {}
        local options = overlay.spec.options
        local count = #options
        local row_h = count == 1 and 108 or 86
        local gap = 12
        local start_y = ui.modal.y + 116
        for index = 1, count do
            ui.shop_options[index] = box(
                ui.modal.x + 26,
                start_y + (index - 1) * (row_h + gap),
                ui.modal.w - 52,
                row_h
            )
        end
        ui.shop_leave = box(
            ui.modal.x + 26,
            ui.modal.y + ui.modal.h - 78,
            ui.modal.w - 52,
            56
        )
    elseif kind == "bestiary" then
        local width = ui.landscape and math.min(820, ui.W - 100)
            or (ui.W - 40)
        local height = math.min(700, ui.H - 20)
        ui.modal = centered_modal(width, height)
        ui.list_rows = {}
        local count = #overlay.list
        local total_pages = math.max(1, math.ceil(count / 5))
        overlay.page = clamp(overlay.page or 1, 1, total_pages)
        local row_gap = 8
        local top = ui.modal.y + 96
        local bottom = ui.modal.y + ui.modal.h - 84
        local row_h = math.floor((bottom - top - row_gap * 4) / 5)
        for slot = 0, 4 do
            local monster_index = overlay.list[(overlay.page - 1) * 5 + slot + 1]
            if monster_index then
                ui.list_rows[#ui.list_rows + 1] = {
                    box = box(
                        ui.modal.x + 24,
                        top + slot * (row_h + row_gap),
                        ui.modal.w - 48,
                        row_h
                    ),
                    monster = monster_index,
                }
            end
        end
        local button_w = math.floor((ui.modal.w - 60 - 12) / 3)
        local y = ui.modal.y + ui.modal.h - 68
        ui.list_close = box(ui.modal.x + 24, y, button_w, 52)
        ui.list_prev = box(ui.modal.x + 24 + button_w + 6, y, button_w, 52)
        ui.list_next = box(
            ui.modal.x + ui.modal.w - 24 - button_w,
            y,
            button_w,
            52
        )
        ui.list_total_pages = total_pages
    elseif kind == "jump" then
        local width = ui.landscape and math.min(780, ui.W - 100)
            or (ui.W - 40)
        local height = ui.landscape and math.min(610, ui.H - 60)
            or 560
        ui.modal = centered_modal(width, height)
        local floors = {}
        for floor = 0, LAST_FLOOR do
            if state.visited[tostring(floor)] then
                floors[#floors + 1] = floor
            end
        end
        overlay.floors = floors
        local total_pages = math.max(1, math.ceil(#floors / 12))
        overlay.page = clamp(overlay.page or 1, 1, total_pages)
        local gap = 8
        local grid_x = ui.modal.x + 24
        local grid_y = ui.modal.y + 102
        local cell_w = math.floor((ui.modal.w - 48 - gap * 3) / 4)
        local cell_h = 78
        ui.jump_cells = {}
        for slot = 0, 11 do
            local floor = floors[(overlay.page - 1) * 12 + slot + 1]
            if floor then
                local column = slot % 4
                local row = math.floor(slot / 4)
                ui.jump_cells[#ui.jump_cells + 1] = {
                    box = box(
                        grid_x + column * (cell_w + gap),
                        grid_y + row * (cell_h + gap),
                        cell_w,
                        cell_h
                    ),
                    floor = floor,
                }
            end
        end
        local button_w = math.floor((ui.modal.w - 60 - 12) / 3)
        local y = ui.modal.y + ui.modal.h - 68
        ui.list_close = box(ui.modal.x + 24, y, button_w, 52)
        ui.list_prev = box(ui.modal.x + 24 + button_w + 6, y, button_w, 52)
        ui.list_next = box(
            ui.modal.x + ui.modal.w - 24 - button_w,
            y,
            button_w,
            52
        )
        ui.list_total_pages = total_pages
    elseif kind == "ending" then
        if ui.landscape then
            ui.modal = box(24, 20, ui.W - 48, ui.H - 40)
        else
            ui.modal = box(12, 42, ui.W - 24, ui.H - 84)
        end
        modal_buttons(ui.modal, "返回标题", "继续")
    end
end

layout = function()
    ui.W, ui.H = gfx.size()
    ui.landscape = ui.W > ui.H
    ui.modal = nil
    ui.modal_primary = nil
    ui.modal_secondary = nil
    if screen == "home" then
        layout_home()
    elseif screen == "settings" then
        layout_settings()
    elseif screen == "help" then
        layout_help()
    else
        layout_game()
    end
    if overlay and screen ~= "help" then
        layout_overlay()
    end
end

draw_panel = function(region, fill, border, radius, stroke)
    gfx.rrect(
        region.x,
        region.y,
        region.w,
        region.h,
        radius or 16,
        fill or G.SURFACE
    )
    if border then
        gfx.ring(
            region.x,
            region.y,
            region.w,
            region.h,
            radius or 16,
            stroke or 2,
            border
        )
    end
end

draw_retro_button = function(region, label, style)
    local primary = style == "primary"
    local disabled = style == "disabled"
    local fill = primary and G.INK
        or (disabled and G.SURFACE or G.PAPER)
    local border = disabled and G.LINE or G.INK
    local color = primary and G.PAPER
        or (disabled and G.MUTED or G.INK)
    draw_panel(region, fill, border, 8, 3)
    local font_size
    if region.h >= 72 then
        font_size = 28
    elseif region.h >= 58 then
        font_size = 25
    else
        font_size = 22
    end
    gfx.text(
        region.x + region.w / 2,
        region.y + math.floor((region.h - font_size * 1.15) / 2),
        label,
        font_size,
        true,
        color,
        1,
        region.w - 18
    )
end

draw_chevron = function(cx, cy, direction, arm, color, stroke)
    if direction == "left" then
        gfx.line(cx + arm * 0.55, cy - arm, cx - arm * 0.45, cy, stroke, color)
        gfx.line(cx - arm * 0.45, cy, cx + arm * 0.55, cy + arm, stroke, color)
    elseif direction == "right" then
        gfx.line(cx - arm * 0.55, cy - arm, cx + arm * 0.45, cy, stroke, color)
        gfx.line(cx + arm * 0.45, cy, cx - arm * 0.55, cy + arm, stroke, color)
    elseif direction == "up" then
        gfx.line(cx - arm, cy + arm * 0.55, cx, cy - arm * 0.45, stroke, color)
        gfx.line(cx, cy - arm * 0.45, cx + arm, cy + arm * 0.55, stroke, color)
    else
        gfx.line(cx - arm, cy - arm * 0.55, cx, cy + arm * 0.45, stroke, color)
        gfx.line(cx, cy + arm * 0.45, cx + arm, cy - arm * 0.55, stroke, color)
    end
end

draw_back_button = function(region)
    draw_panel(region, G.SURFACE, G.INK, 9, 3)
    draw_chevron(
        region.x + region.w / 2,
        region.y + region.h / 2,
        "left",
        math.floor(region.h * 0.18),
        G.INK,
        3
    )
end

draw_portrait = function(cx, cy, size, kind)
    local radius = math.floor(size * 0.46)
    gfx.circle(cx, cy, radius, G.SURFACE)
    gfx.ring(
        cx - radius,
        cy - radius,
        radius * 2,
        radius * 2,
        radius,
        2,
        G.LINE
    )
    if kind == "monster" then
        gfx.circle(cx, cy - 2, radius - 8, G.INK)
        gfx.line(cx - 24, cy - 24, cx - 13, cy - 38, 4, G.INK)
        gfx.line(cx + 24, cy - 24, cx + 13, cy - 38, 4, G.INK)
        gfx.circle(cx - 10, cy - 4, 4, G.PAPER)
        gfx.circle(cx + 10, cy - 4, 4, G.PAPER)
        gfx.line(cx - 12, cy + 15, cx + 12, cy + 15, 3, G.PAPER)
    elseif kind == "fairy" then
        gfx.circle(cx, cy - 8, 12, G.INK)
        gfx.rrect(cx - 17, cy + 2, 34, 32, 10, G.INK)
        gfx.line(cx - 22, cy, cx - 34, cy - 8, 4, G.MUTED)
        gfx.line(cx + 22, cy, cx + 34, cy - 8, 4, G.MUTED)
        gfx.line(cx - 11, cy + 6, cx - 28, cy + 20, 3, G.MUTED)
        gfx.line(cx + 11, cy + 6, cx + 28, cy + 20, 3, G.MUTED)
        gfx.circle(cx, cy - 24, 5, G.INK)
    elseif kind == "thief" then
        gfx.circle(cx, cy - 7, 12, G.PAPER)
        gfx.rrect(cx - 18, cy + 4, 36, 30, 8, G.MUTED)
        gfx.rrect(cx - 17, cy - 17, 34, 8, 4, G.INK)
        gfx.line(cx - 10, cy - 2, cx - 4, cy - 2, 2, G.INK)
        gfx.line(cx + 4, cy - 2, cx + 10, cy - 2, 2, G.INK)
    elseif kind == "princess" then
        gfx.circle(cx, cy - 7, 12, G.PAPER)
        gfx.rrect(cx - 18, cy + 4, 36, 30, 10, G.SURFACE)
        gfx.line(cx - 17, cy - 17, cx - 8, cy - 26, 4, G.INK)
        gfx.line(cx + 17, cy - 17, cx + 8, cy - 26, 4, G.INK)
        gfx.circle(cx, cy - 26, 5, G.INK)
    elseif kind == "merchant" then
        gfx.circle(cx, cy - 8, 12, G.PAPER)
        gfx.rrect(cx - 19, cy + 4, 38, 30, 8, G.SURFACE)
        gfx.rrect(cx - 22, cy - 22, 44, 8, 4, G.INK)
        gfx.circle(cx - 8, cy - 5, 2, G.INK)
        gfx.circle(cx + 8, cy - 5, 2, G.INK)
    elseif kind == "elder" then
        gfx.circle(cx, cy - 7, 12, G.PAPER)
        gfx.rrect(cx - 18, cy + 4, 36, 30, 8, G.MUTED)
        gfx.line(cx - 12, cy - 7, cx - 4, cy - 7, 2, G.INK)
        gfx.line(cx + 4, cy - 7, cx + 12, cy - 7, 2, G.INK)
        gfx.line(cx, cy + 3, cx, cy + 13, 3, G.INK)
    elseif kind == "hint" then
        gfx.text(cx, cy - 22, "?", 42, true, G.INK, 1)
    else
        gfx.circle(cx, cy - 8, 12, G.INK)
        gfx.circle(cx, cy - 7, 7, G.PAPER)
        gfx.rrect(cx - 17, cy + 3, 34, 31, 9, G.INK)
        gfx.line(cx + 14, cy + 10, cx + 29, cy - 6, 4, G.PAPER)
        gfx.line(cx - 15, cy + 8, cx - 25, cy + 22, 4, G.PAPER)
    end
end

local function draw_brick_wall(x, y)
    gfx.fill(x, y, CELL, CELL, G.SURFACE)
    gfx.ring(x, y, CELL, CELL, 3, 3, G.INK)
    gfx.fill(x + 3, y + 19, CELL - 6, 3, G.MUTED)
    gfx.fill(x + 3, y + 38, CELL - 6, 3, G.MUTED)
    gfx.fill(x + 19, y + 3, 3, 16, G.MUTED)
    gfx.fill(x + 39, y + 22, 3, 16, G.MUTED)
    gfx.fill(x + 19, y + 41, 3, 14, G.MUTED)
    gfx.fill(x + 7, y + 7, 7, 3, G.PAPER)
    gfx.fill(x + 28, y + 27, 7, 3, G.PAPER)
    gfx.fill(x + 7, y + 46, 7, 3, G.PAPER)
end

local function draw_outer_wall(x, y, lava)
    if lava then
        gfx.fill(x, y, CELL, CELL, G.SURFACE)
        gfx.ring(x, y, CELL, CELL, 3, 3, G.LINE)
        gfx.line(x + 6, y + 42, x + 20, y + 25, 4, G.INK)
        gfx.line(x + 20, y + 25, x + 34, y + 39, 4, G.INK)
        gfx.line(x + 34, y + 39, x + 50, y + 15, 4, G.MUTED)
    else
        gfx.fill(x, y, CELL, CELL, G.LINE)
        gfx.ring(x, y, CELL, CELL, 3, 3, G.INK)
        gfx.fill(x + 8, y + 8, 6, 6, G.SURFACE)
        gfx.fill(x + 38, y + 14, 6, 6, G.INK)
        gfx.fill(x + 20, y + 40, 5, 5, G.MUTED)
        gfx.fill(x + 44, y + 42, 5, 5, G.MUTED)
    end
end

local function draw_door_tile(x, y, tile)
    local colors = {
        [2] = G.SURFACE,
        [3] = G.MUTED,
        [4] = G.INK,
    }
    local labels = {[2] = "黄", [3] = "蓝", [4] = "红"}
    gfx.rrect(x + 5, y + 3, 40, 44, 8, colors[tile])
    gfx.ring(x + 5, y + 3, 40, 44, 8, 3, tile == 4 and G.PAPER or G.INK)
    gfx.rrect(x + 14, y + 8, 22, 36, 9, tile == 4 and G.MUTED or G.PAPER)
    gfx.circle(x + 25, y + 27, 5, tile == 4 and G.INK or G.MUTED)
    gfx.text(x + 25, y + 32, labels[tile], 12, true, G.INK, 1)
end

local function draw_key_tile(x, y, tile)
    local colors = {[6] = G.INK, [7] = G.MUTED, [8] = G.LINE}
    local labels = {[6] = "黄", [7] = "蓝", [8] = "红"}
    local color = colors[tile]
    gfx.circle(x + 14, y + 18, 8, color)
    gfx.circle(x + 14, y + 18, 4, G.PAPER)
    gfx.line(x + 20, y + 24, x + 35, y + 39, 4, color)
    gfx.line(x + 28, y + 32, x + 34, y + 26, 4, color)
    gfx.line(x + 33, y + 37, x + 39, y + 31, 4, color)
    gfx.text(x + 36, y + 3, labels[tile], 13, true, color, 2)
end

local function draw_gem_tile(x, y, tile)
    local defense = tile == 9
    local gem_color = defense and G.MUTED or G.INK
    gfx.line(x + 25, y + 6, x + 10, y + 25, 4, gem_color)
    gfx.line(x + 25, y + 6, x + 40, y + 25, 4, gem_color)
    gfx.line(x + 10, y + 25, x + 25, y + 43, 4, gem_color)
    gfx.line(x + 40, y + 25, x + 25, y + 43, 4, gem_color)
    gfx.fill(x + 19, y + 18, 12, 12, gem_color)
    gfx.text(x + 25, y + 23, defense and "防" or "攻", 13, true, G.PAPER, 1)
end

local function draw_potion_tile(x, y, tile)
    local big = tile == 12
    gfx.rrect(x + 15, y + 17, 20, 27, 7, big and G.INK or G.SURFACE)
    gfx.ring(x + 15, y + 17, 20, 27, 7, 2, G.INK)
    gfx.fill(x + 20, y + 11, 10, 7, G.INK)
    gfx.line(x + 17, y + 8, x + 33, y + 8, 4, G.INK)
    gfx.fill(x + 22, y + 25, 6, 12, G.PAPER)
    gfx.fill(x + 19, y + 28, 12, 6, G.PAPER)
    gfx.text(x + 25, y + 36, big and "大" or "小", 12, true, G.INK, 1)
end

local function draw_sword_tile(x, y, tile)
    local values = {[71] = 10, [72] = 40, [73] = 70, [74] = 110, [75] = 150}
    gfx.line(x + 18, y + 40, x + 37, y + 8, 5, G.INK)
    gfx.line(x + 13, y + 31, x + 30, y + 36, 4, G.MUTED)
    gfx.line(x + 13, y + 41, x + 22, y + 31, 4, G.INK)
    gfx.text(x + 25, y + 34, "+" .. values[tile], 13, true, G.INK, 1)
end

local function draw_shield_tile(x, y, tile)
    local values = {[76] = 10, [77] = 30, [78] = 85, [79] = 120, [80] = 190}
    local fill = tile == 80 and G.INK or (tile >= 78 and G.MUTED or G.SURFACE)
    gfx.rrect(x + 11, y + 8, 28, 34, 10, fill)
    gfx.ring(x + 11, y + 8, 28, 34, 10, 3, G.INK)
    gfx.line(x + 25, y + 13, x + 25, y + 37, 3, tile == 80 and G.PAPER or G.INK)
    gfx.text(x + 25, y + 33, "+" .. values[tile], 13, true, tile == 80 and G.PAPER or G.INK, 1)
end

local function draw_staff_tile(x, y, tile)
    gfx.line(x + 25, y + 13, x + 25, y + 43, 5, G.INK)
    gfx.circle(x + 25, y + 13, 10, tile == 202 and G.INK or G.MUTED)
    gfx.circle(x + 25, y + 13, 5, G.PAPER)
    gfx.line(x + 16, y + 12, x + 8, y + 5, 3, G.INK)
    gfx.line(x + 34, y + 12, x + 42, y + 5, 3, G.INK)
    gfx.text(x + 25, y + 33, tile == 202 and "炎" or "心", 14, true, G.INK, 1)
end

local function draw_special_item(x, y, tile)
    local glyphs = {
        [30] = "飞", [31] = "羽", [32] = "十", [33] = "水",
        [34] = "徽", [35] = "罗", [36] = "盒", [38] = "锤",
        [39] = "金",
    }
    local fills = {
        [32] = G.INK, [33] = G.MUTED, [34] = G.SURFACE,
        [35] = G.SURFACE, [38] = G.MUTED, [39] = G.INK,
    }
    local fill = fills[tile] or G.SURFACE
    local color = (tile == 32 or tile == 39) and G.PAPER or G.INK
    if tile == 32 then
        gfx.line(x + 25, y + 8, x + 25, y + 42, 7, G.INK)
        gfx.line(x + 10, y + 23, x + 40, y + 23, 7, G.INK)
        gfx.circle(x + 25, y + 23, 6, G.PAPER)
        gfx.circle(x + 25, y + 23, 3, G.INK)
    elseif tile == 30 or tile == 31 then
        gfx.line(x + 9, y + 13, x + 25, y + 29, 4, G.INK)
        gfx.line(x + 41, y + 13, x + 25, y + 29, 4, G.INK)
        gfx.line(x + 25, y + 29, x + 25, y + 44, 4, G.INK)
        if tile == 31 then
            gfx.line(x + 15, y + 37, x + 35, y + 37, 4, G.INK)
        end
    else
        gfx.rrect(x + 7, y + 7, 36, 36, 10, fill)
        if tile ~= 34 then
            gfx.ring(x + 7, y + 7, 36, 36, 10, 2, G.INK)
        end
    end
    gfx.text(x + 25, y + 18, glyphs[tile] or "?", 20, true, color, 1)
end

local function draw_npc_tile(x, y, tile)
    local glyphs = {[24] = "仙", [25] = "偷", [26] = "老", [27] = "商", [28] = "公"}
    local fills = {[24] = G.SURFACE, [25] = G.MUTED, [26] = G.SURFACE, [27] = G.MUTED, [28] = G.SURFACE}
    gfx.rrect(x + 11, y + 20, 28, 25, 9, fills[tile] or G.SURFACE)
    gfx.circle(x + 25, y + 17, 11, G.PAPER)
    gfx.ring(x + 14, y + 6, 22, 22, 11, 2, G.INK)
    if tile == 24 then
        gfx.line(x + 12, y + 16, x + 5, y + 11, 3, G.MUTED)
        gfx.line(x + 38, y + 16, x + 45, y + 11, 3, G.MUTED)
        gfx.circle(x + 25, y + 3, 3, G.INK)
    end
    gfx.text(x + 25, y + 28, glyphs[tile] or "人", 15, true, G.INK, 1)
end

local function draw_monster_tile(x, y, index, monster)
    local family = monster.family
    if family == "slime" then
        gfx.rrect(x + 8, y + 18, 34, 25, 11, G.SURFACE)
        gfx.ring(x + 8, y + 18, 34, 25, 11, 3, G.INK)
        gfx.circle(x + 17, y + 28, 4, G.PAPER)
        gfx.circle(x + 33, y + 28, 4, G.PAPER)
        gfx.circle(x + 17, y + 28, 2, G.INK)
        gfx.circle(x + 33, y + 28, 2, G.INK)
        gfx.line(x + 20, y + 37, x + 30, y + 37, 3, G.INK)
    elseif family == "bat" then
        gfx.line(x + 25, y + 22, x + 5, y + 12, 5, G.INK)
        gfx.line(x + 25, y + 22, x + 45, y + 12, 5, G.INK)
        gfx.line(x + 8, y + 13, x + 3, y + 30, 4, G.MUTED)
        gfx.line(x + 42, y + 13, x + 47, y + 30, 4, G.MUTED)
        gfx.rrect(x + 16, y + 13, 18, 26, 9, G.INK)
        gfx.circle(x + 21, y + 22, 3, G.PAPER)
        gfx.circle(x + 29, y + 22, 3, G.PAPER)
        gfx.line(x + 20, y + 8, x + 16, y + 3, 3, G.INK)
        gfx.line(x + 30, y + 8, x + 34, y + 3, 3, G.INK)
    elseif family == "bone" then
        gfx.circle(x + 25, y + 19, 13, G.PAPER)
        gfx.ring(x + 12, y + 6, 26, 26, 13, 3, G.INK)
        gfx.circle(x + 19, y + 18, 4, G.INK)
        gfx.circle(x + 31, y + 18, 4, G.INK)
        gfx.line(x + 17, y + 35, x + 33, y + 35, 4, G.INK)
        gfx.line(x + 20, y + 40, x + 30, y + 40, 3, G.MUTED)
        gfx.fill(x + 23, y + 25, 4, 4, G.INK)
    elseif family == "mage" then
        gfx.line(x + 8, y + 23, x + 25, y + 4, 4, G.INK)
        gfx.line(x + 25, y + 4, x + 42, y + 23, 4, G.INK)
        gfx.rrect(x + 12, y + 19, 26, 26, 9, G.MUTED)
        gfx.circle(x + 25, y + 21, 8, G.PAPER)
        gfx.fill(x + 20, y + 20, 3, 3, G.INK)
        gfx.fill(x + 28, y + 20, 3, 3, G.INK)
        gfx.line(x + 38, y + 11, x + 38, y + 43, 3, G.INK)
        gfx.circle(x + 38, y + 10, 4, G.PAPER)
    elseif family == "beast" then
        gfx.circle(x + 25, y + 25, 15, G.MUTED)
        gfx.ring(x + 10, y + 10, 30, 30, 15, 3, G.INK)
        gfx.line(x + 13, y + 14, x + 8, y + 4, 4, G.INK)
        gfx.line(x + 37, y + 14, x + 42, y + 4, 4, G.INK)
        gfx.circle(x + 19, y + 23, 3, G.PAPER)
        gfx.circle(x + 31, y + 23, 3, G.PAPER)
        gfx.rrect(x + 20, y + 30, 10, 7, 3, G.INK)
    elseif family == "guard" or family == "king" then
        gfx.rrect(x + 10, y + 19, 30, 26, 9, family == "king" and G.INK or G.SURFACE)
        gfx.circle(x + 25, y + 18, 12, G.PAPER)
        gfx.ring(x + 13, y + 6, 24, 24, 12, 4, G.INK)
        gfx.line(x + 25, y + 3, x + 25, y + 12, 4, G.INK)
        if family == "king" then
            gfx.line(x + 15, y + 4, x + 19, y + 12, 3, G.INK)
            gfx.line(x + 35, y + 4, x + 31, y + 12, 3, G.INK)
        end
        gfx.fill(x + 19, y + 18, 3, 3, G.INK)
        gfx.fill(x + 28, y + 18, 3, 3, G.INK)
        if family == "guard" then
            gfx.rrect(x + 34, y + 26, 11, 17, 4, G.MUTED)
        else
            gfx.circle(x + 25, y + 32, 5, G.PAPER)
        end
    elseif family == "sword" then
        gfx.circle(x + 25, y + 16, 11, G.PAPER)
        gfx.ring(x + 14, y + 5, 22, 22, 11, 3, G.INK)
        gfx.rrect(x + 12, y + 25, 26, 19, 6, G.MUTED)
        gfx.line(x + 11, y + 39, x + 36, y + 10, 4, G.INK)
        gfx.line(x + 35, y + 39, x + 10, y + 8, 4, G.MUTED)
    elseif family == "stone" then
        gfx.rrect(x + 8, y + 8, 34, 36, 6, G.MUTED)
        gfx.ring(x + 8, y + 8, 34, 36, 6, 3, G.INK)
        gfx.fill(x + 16, y + 20, 5, 5, G.PAPER)
        gfx.fill(x + 29, y + 20, 5, 5, G.PAPER)
        gfx.line(x + 17, y + 34, x + 33, y + 34, 3, G.INK)
        gfx.line(x + 11, y + 13, x + 18, y + 18, 2, G.INK)
    elseif family == "demon" then
        gfx.circle(x + 25, y + 23, 15, G.INK)
        gfx.line(x + 12, y + 14, x + 5, y + 3, 4, G.INK)
        gfx.line(x + 38, y + 14, x + 45, y + 3, 4, G.INK)
        gfx.line(x + 15, y + 9, x + 25, y + 5, 3, G.PAPER)
        gfx.line(x + 25, y + 5, x + 35, y + 9, 3, G.PAPER)
        gfx.circle(x + 18, y + 23, 4, G.PAPER)
        gfx.circle(x + 32, y + 23, 4, G.PAPER)
        gfx.line(x + 17, y + 33, x + 25, y + 38, 3, G.PAPER)
        gfx.line(x + 33, y + 33, x + 25, y + 38, 3, G.PAPER)
    else
        gfx.circle(x + 25, y + 25, 15, G.INK)
    end
    gfx.circle(x + 40, y + 40, 9, G.PAPER)
    gfx.text(x + 40, y + 31, FAMILY_BADGE[family] or "怪", 13, true, G.INK, 1)
end

local function draw_tile_floor(x, y, tile)
    gfx.fill(x, y, CELL, CELL, G.PAPER)
    gfx.ring(x, y, CELL, CELL, 2, 2, G.SURFACE)
    gfx.fill(x + 8, y + 8, 4, 4, G.SURFACE)
    gfx.fill(x + CELL - 12, y + CELL - 12, 4, 4, G.SURFACE)
    if tile == 15 then
        gfx.fill(x, y, CELL, CELL, G.SURFACE)
        gfx.line(x, y + 19, x + CELL, y + 19, 4, G.INK)
        gfx.line(x, y + 39, x + CELL, y + 39, 4, G.INK)
        gfx.line(x + 19, y, x + 19, y + CELL, 4, G.INK)
        gfx.line(x + 39, y, x + 39, y + CELL, 4, G.INK)
    elseif tile == 19 then
        draw_outer_wall(x, y, true)
    elseif tile == 20 then
        draw_outer_wall(x, y, false)
    elseif tile == 1 then
        draw_brick_wall(x, y)
    end
end

local function draw_stairs(x, y, upward)
    gfx.rrect(x + 4, y + 4, 42, 42, 7, G.SURFACE)
    for step = 0, 3 do
        local line_y = y + 37 - step * 7
        local inset = 9 + step * 2
        gfx.line(x + inset + 10, line_y, x + 42 - inset, line_y, 3, G.INK)
    end
    draw_chevron(x + 25, y + 13, upward and "up" or "down", 6, G.INK, 3)
end

local function draw_tile_art(x, y, tile, floor, row, column)
    local ax = x + 4
    local ay = y + 4
    if tile == 1 then
        return
    elseif tile == 2 or tile == 3 or tile == 4 then
        draw_door_tile(ax, ay, tile)
    elseif tile == 5 then
        gfx.rrect(ax + 7, ay + 8, 36, 35, 6, G.MUTED)
        gfx.ring(ax + 7, ay + 8, 36, 35, 6, 3, G.INK)
        gfx.circle(ax + 25, ay + 25, 6, G.PAPER)
        gfx.fill(ax + 23, ay + 24, 4, 8, G.INK)
        if floor == 24 and row == 6 and column == 5 then
            gfx.text(ax + 25, ay + 34, "封", 12, true, G.INK, 1)
        end
    elseif tile == 6 or tile == 7 or tile == 8 then
        draw_key_tile(ax, ay, tile)
    elseif tile == 9 or tile == 10 then
        draw_gem_tile(ax, ay, tile)
    elseif tile == 11 or tile == 12 then
        draw_potion_tile(ax, ay, tile)
    elseif tile == 13 or tile == 14 then
        draw_stairs(ax, ay, tile == 13)
    elseif tile == 15 or tile == 19 or tile == 20 then
        return
    elseif tile == 21 or tile == 22 or tile == 23 then
        gfx.rrect(ax + 3, ay + 10, 44, 18, 5, G.INK)
        for stripe = 0, 3 do
            gfx.fill(ax + 6 + stripe * 11, ay + 12, 6, 14, G.PAPER)
        end
        gfx.fill(ax + 7, ay + 28, 36, 18, G.SURFACE)
        if tile == 22 then
            gfx.text(ax + 25, ay + 27, "商", 18, true, G.INK, 1)
        end
    elseif tile >= 24 and tile <= 28 then
        draw_npc_tile(ax, ay, tile)
    elseif tile == 30 or tile == 31 or tile == 32 or tile == 33
        or tile == 34 or tile == 35 or tile == 36 or tile == 38
        or tile == 39 then
        draw_special_item(ax, ay, tile)
    elseif tile >= 71 and tile <= 75 then
        draw_sword_tile(ax, ay, tile)
    elseif tile >= 76 and tile <= 80 then
        draw_shield_tile(ax, ay, tile)
    elseif tile == 115 then
        gfx.rrect(ax + 7, ay + 6, 36, 38, 5, G.SURFACE)
        for bar = 0, 3 do
            gfx.line(ax + 12 + bar * 8, ay + 8, ax + 12 + bar * 8, ay + 42, 3, G.INK)
        end
        gfx.line(ax + 8, ay + 18, ax + 42, ay + 18, 3, G.INK)
        gfx.line(ax + 8, ay + 34, ax + 42, ay + 34, 3, G.INK)
    elseif tile == 119 or tile == 129 then
        gfx.rrect(ax + 10, ay + 8, 30, 34, 7, G.SURFACE)
        gfx.ring(ax + 10, ay + 8, 30, 34, 7, 2, G.INK)
        gfx.text(ax + 25, ay + 12, "!", 24, true, G.INK, 1)
    elseif tile == 202 or tile == 203 then
        draw_staff_tile(ax, ay, tile)
    elseif tile >= 181 and tile <= 199 then
        return
    end
    local monster_index = tile_monster_index(tile)
    if monster_index then
        draw_monster_tile(ax, ay, monster_index, get_monster(monster_index))
    end
end

local function draw_final_boss(board)
    local center = active_cells[index_of(3, 5)] or 0
    if center ~= 188 and center ~= 198 then
        return
    end
    local x = board.x + 4 * STRIDE
    local y = board.y + 1 * STRIDE
    local w = 3 * STRIDE - GAP
    local h = w
    gfx.fill(x, y, w, h, G.PAPER)
    local dragon = center == 198
    if dragon then
        gfx.line(x + 18, y + 64, x + 52, y + 28, 10, G.INK)
        gfx.line(x + w - 18, y + 64, x + w - 52, y + 28, 10, G.INK)
        gfx.line(x + 24, y + 44, x + 4, y + 22, 7, G.MUTED)
        gfx.line(x + w - 24, y + 44, x + w - 4, y + 22, 7, G.MUTED)
        gfx.rrect(x + 36, y + 24, w - 72, h - 48, 30, G.INK)
        gfx.line(x + 48, y + 36, x + 62, y + 10, 6, G.INK)
        gfx.line(x + w - 48, y + 36, x + w - 62, y + 10, 6, G.INK)
        gfx.circle(x + 58, y + 68, 8, G.PAPER)
        gfx.circle(x + w - 58, y + 68, 8, G.PAPER)
        gfx.line(x + 52, y + 100, x + 76, y + 111, 5, G.PAPER)
        gfx.line(x + w - 52, y + 100, x + w - 76, y + 111, 5, G.PAPER)
        gfx.text(x + w / 2, y + h - 38, "魔龙", 24, true, G.PAPER, 1)
    else
        gfx.rrect(x + 34, y + 18, w - 68, h - 36, 38, G.INK)
        gfx.line(x + 48, y + 42, x + 24, y + 10, 8, G.INK)
        gfx.line(x + w - 48, y + 42, x + w - 24, y + 10, 8, G.INK)
        gfx.line(x + 28, y + 96, x + 8, y + 126, 7, G.MUTED)
        gfx.line(x + w - 28, y + 96, x + w - 8, y + 126, 7, G.MUTED)
        gfx.circle(x + 58, y + 70, 9, G.PAPER)
        gfx.circle(x + w - 58, y + 70, 9, G.PAPER)
        gfx.line(x + 52, y + 106, x + w - 52, y + 106, 5, G.PAPER)
        gfx.text(x + w / 2, y + h - 38, "血影", 24, true, G.PAPER, 1)
    end
end

local function draw_hero(x, y)
    gfx.fill(x + 9, y + 40, 32, 4, G.LINE)
    gfx.rrect(x + 13, y + 20, 24, 21, 7, G.INK)
    gfx.circle(x + 25, y + 18, 10, G.INK)
    gfx.circle(x + 25, y + 19, 6, G.PAPER)
    gfx.fill(x + 22, y + 18, 2, 2, G.INK)
    gfx.fill(x + 27, y + 18, 2, 2, G.INK)
    gfx.line(x + 38, y + 38, x + 45, y + 8, 4, G.PAPER)
    gfx.line(x + 12, y + 28, x + 5, y + 22, 4, G.PAPER)
    gfx.rrect(x + 4, y + 24, 12, 16, 4, G.SURFACE)
end

do
    local function draw_board_cell(row, column)
        local board = ui.board
        local tile = active_cells[index_of(row, column)] or 0
        local x = board.x + column * STRIDE
        local y = board.y + row * STRIDE
        draw_tile_floor(x, y, tile)
        draw_tile_art(x, y, tile, state.floor, row, column)
    end

    draw_board = function()
        local board = ui.board
        gfx.rrect(
            board.x - 6,
            board.y - 6,
            board.w + 12,
            board.h + 12,
            8,
            G.INK
        )
        gfx.rrect(
            board.x - 4,
            board.y - 4,
            board.w + 8,
            board.h + 8,
            5,
            G.LINE
        )
        for row = 0, GRID - 1 do
            for column = 0, GRID - 1 do
                draw_board_cell(row, column)
            end
        end
        draw_final_boss(board)
        draw_hero(
            board.x + state.x * STRIDE + 4,
            board.y + state.y * STRIDE + 4
        )
    end

    local function draw_board_dirty(dirty)
        local center = active_cells[index_of(3, 5)] or 0
        if center == 188 or center == 198 then
            draw_board()
            return
        end
        for index in pairs(dirty) do
            local row, column = row_col_of(index)
            draw_board_cell(row, column)
        end
        local board = ui.board
        draw_hero(
            board.x + state.x * STRIDE + 4,
            board.y + state.y * STRIDE + 4
        )
    end

    fast_ops.draw = draw_board_dirty
end

local function update_keys()
    local left_label = "返回"
    local right_label = nil
    if overlay then
        if overlay.kind == "dialogue" then
            left_label = "跳过"
            right_label = overlay.fullscreen
                and "继续"
                or (overlay.index < #overlay.pages and "继续" or "结束")
        elseif overlay.kind == "menu" then
            left_label = "关闭"
            right_label = "—"
        elseif overlay.kind == "saves" then
            left_label = "返回"
            right_label = "—"
        elseif overlay.kind == "info" then
            left_label = "关闭"
            right_label = "关闭"
        elseif overlay.kind == "notice" then
            left_label = "关闭"
            right_label = "继续"
        elseif overlay.kind == "battle" then
            left_label = "—"
            if overlay.phase == "victory" then
                right_label = "继续"
            elseif overlay.phase == "reward" then
                right_label = "收下"
            elseif overlay.phase == "defeat" then
                right_label = "返回"
            else
                right_label = "跳过"
            end
        elseif overlay.kind == "battle_result" then
            left_label = "—"
            right_label = "确定"
        elseif overlay.kind == "shop" then
            left_label = "离开"
            right_label = "关闭"
        elseif overlay.kind == "confirm" then
            left_label = "取消"
            right_label = "确定"
        elseif overlay.kind == "bestiary" or overlay.kind == "jump" then
            left_label = "返回"
            right_label = overlay.page < (ui.list_total_pages or 1)
                and "下一页"
                or "关闭"
        elseif overlay.kind == "ending" then
            left_label = "返回"
            right_label = overlay.index < #overlay.pages and "继续" or "再启"
        end
    elseif screen == "home" then
        left_label = "退出"
        local progress = progress_state()
        right_label = progress and not progress.finished and "继续" or "开始"
    elseif screen == "settings" then
        left_label = "返回"
        right_label = "—"
    elseif screen == "help" then
        left_label = "返回"
        right_label = "—"
    elseif screen == "game" then
        left_label = "返回"
        right_label = fast_ops.walk and "取消" or "菜单"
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
    action_counter = 0
end

local present

do
    local function union_box(first, second)
        if not first then
            return second
        end
        if not second then
            return first
        end
        local left = math.min(first.x, second.x)
        local top = math.min(first.y, second.y)
        local right = math.max(
            first.x + first.w,
            second.x + second.w
        )
        local bottom = math.max(
            first.y + first.h,
            second.y + second.h
        )
        return box(left, top, right - left, bottom - top)
    end

    local function copy_cells(cells)
        local result = {}
        if cells then
            for index = 1, CELL_COUNT do
                result[index] = cells[index] or 0
            end
        end
        return result
    end

    local function stat_signature()
        return state.lv
            .. "\2" .. state.hp
            .. "\2" .. state.gold
            .. "\2" .. state.atk
            .. "\2" .. state.def
            .. "\2" .. state.exp
    end

    local function key_signature()
        local hidden = state.flags.gave_staves
            and "封印已解"
            or (state.flags.hidden and "隐藏线开启" or "隐藏线未开启")
        return state.yk
            .. "\2" .. state.bk
            .. "\2" .. state.rk
            .. "\2" .. hidden
    end

    local function inspector_signature()
        local selected_id = -1
        if selected then
            selected_id = selected.row * GRID + selected.column
        end
        local detail = message
        if fast_ops.walk_moving then
            detail = "\3" .. (fast_ops.walk_msg or "")
        end
        return selected_id
            .. "\1" .. detail
            .. "\1" .. state.floor
            .. "\1" .. state.atk
            .. "\1" .. state.def
            .. "\1" .. state.hp
            .. "\1" .. (state.flags.emblem and "1" or "0")
            .. "\1" .. (state.flags.compass and "1" or "0")
    end

    local function capture_fast_view()
        if not state then
            return nil
        end
        return {
            floor = state.floor,
            x = state.x,
            y = state.y,
            cells = copy_cells(active_cells),
            hud = {
                stats = stat_signature(),
                keys = key_signature(),
                clock = format_time(state.time),
            },
            inspector = {
                data = inspector_signature(),
                buttons = (state.flags.emblem and "1" or "0")
                    .. (state.flags.compass and "1" or "0"),
            },
        }
    end

    local function cell_region(row, column)
        return box(
            ui.board.x + column * STRIDE - 2,
            ui.board.y + row * STRIDE - 2,
            CELL + 4,
            CELL + 4
        )
    end

    local function add_board_dirty(dirty, bounds, row, column)
        local index = index_of(row, column)
        if dirty[index] then
            return bounds
        end
        dirty[index] = true
        return union_box(bounds, cell_region(row, column))
    end

    local function collect_board_dirty(before)
        local dirty = {}
        local bounds = nil
        if not active_cells or before.floor ~= state.floor then
            return dirty, bounds
        end
        for index = 1, CELL_COUNT do
            if (active_cells[index] or 0)
                ~= (before.cells[index] or 0) then
                local row, column = row_col_of(index)
                bounds = add_board_dirty(
                    dirty,
                    bounds,
                    row,
                    column
                )
            end
        end
        if before.x ~= state.x or before.y ~= state.y then
            bounds = add_board_dirty(
                dirty,
                bounds,
                before.y,
                before.x
            )
            bounds = add_board_dirty(
                dirty,
                bounds,
                state.y,
                state.x
            )
        end
        return dirty, bounds
    end

    local function update_hud(before, covered)
        local function skip(region)
            return covered
                and region.x >= covered.x
                and region.y >= covered.y
                and region.x + region.w <= covered.x + covered.w
                and region.y + region.h <= covered.y + covered.h
        end
        local stats_changed = stat_signature() ~= before.stats
        local keys_changed = key_signature() ~= before.keys
        local clock = format_time(state.time)
        local clock_changed = clock ~= before.clock
        if not stats_changed and not keys_changed and not clock_changed then
            return false
        end
        if stats_changed or clock_changed then
            draw_stat_cards()
        end
        draw_key_strip()
        if stats_changed and keys_changed then
            if not skip(ui.hud_region) then
                flush_rect("page", ui.hud_region)
            end
        elseif stats_changed then
            if not skip(ui.hud_top_region) then
                flush_rect("page", ui.hud_top_region)
            end
        elseif keys_changed then
            if not skip(ui.keys_region) then
                flush_rect("page", ui.keys_region)
            end
        elseif clock_changed then
            if not skip(ui.clock_region) then
                flush_rect("fast", ui.clock_region)
            end
        end
        return true
    end

    local function update_inspector(before, covered)
        local function skip(region)
            return covered
                and region.x >= covered.x
                and region.y >= covered.y
                and region.x + region.w <= covered.x + covered.w
                and region.y + region.h <= covered.y + covered.h
        end
        local content_changed = inspector_signature() ~= before.data
        local buttons = (state.flags.emblem and "1" or "0")
            .. (state.flags.compass and "1" or "0")
        local buttons_changed = buttons ~= before.buttons
        if not content_changed and not buttons_changed then
            return false
        end
        draw_inspector()
        if content_changed and not skip(ui.inspector_flush) then
            flush_rect("page", ui.inspector_flush)
        end
        if buttons_changed and not skip(ui.utility_region) then
            flush_rect("page", ui.utility_region)
        end
        return true
    end

    local function maybe_full_refresh()
        local steps = settings
            and settings.full_refresh_steps
            or FULL_REFRESH_STEPS
        if action_counter >= steps then
            action_counter = 0
            gfx.flush("full")
        end
    end

    local function present_move(before, split_cells, covered)
        local function skip(region)
            return covered
                and region.x >= covered.x
                and region.y >= covered.y
                and region.x + region.w <= covered.x + covered.w
                and region.y + region.h <= covered.y + covered.h
        end
        if not before then
            present("page")
            return
        end
        if screen ~= "game" or overlay or before.floor ~= state.floor then
            present("page")
            return
        end

        local refreshed = false
        local dirty, board_bounds = collect_board_dirty(before)
        if board_bounds then
            fast_ops.draw(dirty)
            if split_cells then
                for index in pairs(dirty) do
                    local row, column = row_col_of(index)
                    local region = cell_region(row, column)
                    if not skip(region) then
                        flush_rect("fast", region)
                    end
                end
            elseif not skip(board_bounds) then
                flush_rect("fast", board_bounds)
            end
            refreshed = true
        end
        if update_hud(before.hud, covered) then
            refreshed = true
        end
        if update_inspector(before.inspector, covered) then
            refreshed = true
        end
        if refreshed then
            action_counter = action_counter + 1
            maybe_full_refresh()
        end
        battle_ops.maybe_start_timer()
        audio_ops.sync()
    end

    local directions = {-GRID, GRID, -1, 1}

    local function auto_move_to(row, column)
        if not state
            or state.finished
            or screen ~= "game"
            or overlay then
            return
        end
        local target_index = index_of(row, column)
        local target_tile = active_cells[target_index] or 0
        local stair = target_tile == 13 or target_tile == 14
        if not stair and target_tile ~= 0
            and target_tile ~= 97
            and target_tile ~= 98
            and target_tile ~= 99 then
            selected = nil
            message = "只能双击空地或楼梯。"
            present("fast")
            return
        end
        if row == state.y and column == state.x then
            selected = nil
            message = "已在该格。"
            present("fast")
            return
        end
        local start_index = index_of(state.y, state.x)
        local queue = {start_index}
        local seen = {[start_index] = true}
        local head = 1
        local reachable = false
        while head <= #queue do
            local current = queue[head]
            head = head + 1
            if current == target_index then
                reachable = true
                break
            end
            local _, current_column = row_col_of(current)
            for offset, delta in ipairs(directions) do
                local next_index = current + delta
                if next_index >= 1 and next_index <= CELL_COUNT
                    and not (offset == 3 and current_column == 0)
                    and not (offset == 4
                        and current_column == GRID - 1) then
                    local tile = active_cells[next_index] or 0
                    if not seen[next_index]
                        and (tile == 0
                            or tile == 97
                            or tile == 98
                            or tile == 99) then
                        seen[next_index] = true
                        queue[#queue + 1] = next_index
                    end
                end
            end
        end
        local stair_row, stair_column
        if stair then
            for offset, delta in ipairs(directions) do
                local next_index = target_index + delta
                local _, target_column = row_col_of(target_index)
                if next_index >= 1 and next_index <= CELL_COUNT
                    and not (offset == 3 and target_column == 0)
                    and not (offset == 4
                        and target_column == GRID - 1)
                    and seen[next_index] then
                    stair_row, stair_column =
                        row_col_of(next_index)
                    reachable = true
                    break
                end
            end
        end
        if not reachable then
            selected = nil
            message = "目标不可达。"
            present("fast")
            return
        end
        local before = capture_fast_view()
        if stair then
            local old_column = state.x
            local old_row = state.y
            state.x = stair_column
            state.y = stair_row
            selected = nil
            local result = attempt_move(
                column - stair_column,
                row - stair_row
            )
            if result == "page" or result == "modal" then
                present(result)
            else
                state.x = old_column
                state.y = old_row
                message = "这道楼梯目前无法使用。"
                present_move(before)
            end
            return
        end
        state.x = column
        state.y = row
        tick_time()
        fast_ops.mark_dirty()
        present_move(before, true)
    end

    local function modal_region()
        if not ui.modal then
            return nil
        end
        return box(
            ui.modal.x - 6,
            ui.modal.y - 6,
            ui.modal.w + 12,
            ui.modal.h + 12
        )
    end

    local function leave_overlay(before, action)
        layout()
        local old_modal = modal_region()
        local context = overlay and overlay.before or before
        if not context and screen == "game" and state then
            context = capture_fast_view()
        end
        overlay = nil
        if action then
            action()
        end
        persist()
        if not old_modal or screen ~= "game" then
            present("page")
            return
        end
        layout()
        update_keys()
        if overlay then
            overlay.before = overlay.before or context
            if overlay.kind == "ending" then
                present("page")
                return
            end
            draw_current()
            local next_modal = modal_region()
            flush_rect(
                "page",
                next_modal and union_box(old_modal, next_modal)
                    or old_modal
            )
            return
        end
        if context and context.floor ~= state.floor then
            present("page")
            return
        end
        draw_current()
        flush_rect("page", old_modal)
        if context then
            present_move(context, false, old_modal)
        end
    end

    fast_ops.cancel_walk = function(silent)
        if not fast_ops.walk then
            return
        end
        local was_moving = fast_ops.walk_moving
        fast_ops.walk = nil
        fast_ops.walk_at = nil
        fast_ops.walk_moving = nil
        fast_ops.walk_msg = nil
        audio_ops.timer_clear("walk")
        if was_moving and not silent
            and screen == "game" and not overlay then
            draw_inspector()
            flush_rect("page", ui.inspector_flush)
        end
        update_keys()
    end

    fast_ops.walk_input_ignored = function(stage)
        local moving = fast_ops.walk_moving
        if not fast_ops.walk
            and not fast_ops.walk_touch
            and not (fast_ops.walk_swipe and stage == "swipe") then
            if stage == "down" then
                fast_ops.walk_swipe = false
            end
            return false
        end
        if moving
            and fast_ops.walk_msg
                ~= "自动寻路中，请稍后再试。" then
            fast_ops.walk_msg =
                "自动寻路中，请稍后再试。"
            draw_inspector()
            flush_rect("fast", ui.inspector_flush)
        end
        if stage == "down" or stage == "move" then
            fast_ops.walk_touch = true
        elseif stage == "up" then
            fast_ops.walk_touch = false
            fast_ops.walk_swipe = true
        elseif stage == "swipe" then
            fast_ops.walk_touch = false
            fast_ops.walk_swipe = false
        end
        return true
    end

    fast_ops.begin_walk = function(row, column)
        fast_ops.cancel_walk(true)
        fast_ops.walk_touch = false
        fast_ops.walk_swipe = false
        if not state or state.finished
            or screen ~= "game" or overlay then
            return false
        end
        local target_index = index_of(row, column)
        local target_tile = active_cells[target_index] or 0
        local stair = target_tile == 13 or target_tile == 14
        if not stair and target_tile ~= 0
            and target_tile ~= 97
            and target_tile ~= 98
            and target_tile ~= 99 then
            return false
        end
        if row == state.y and column == state.x then
            return false
        end
        local start_index = index_of(state.y, state.x)
        local queue = {start_index}
        local seen = {[start_index] = true}
        local prev = {}
        local depth = {[start_index] = 0}
        local head = 1
        local goal = nil
        while head <= #queue do
            local current = queue[head]
            head = head + 1
            if not stair and current == target_index then
                goal = current
                break
            end
            local _, current_column = row_col_of(current)
            for offset, delta in ipairs(directions) do
                local next_index = current + delta
                if next_index >= 1 and next_index <= CELL_COUNT
                    and not (offset == 3 and current_column == 0)
                    and not (offset == 4
                        and current_column == GRID - 1) then
                    local tile = active_cells[next_index] or 0
                    if not seen[next_index]
                        and (tile == 0 or tile == 97
                            or tile == 98 or tile == 99) then
                        seen[next_index] = true
                        prev[next_index] = current
                        depth[next_index] = depth[current] + 1
                        queue[#queue + 1] = next_index
                    end
                end
            end
        end
        if stair then
            local _, target_column = row_col_of(target_index)
            for offset, delta in ipairs(directions) do
                local next_index = target_index + delta
                if next_index >= 1 and next_index <= CELL_COUNT
                    and not (offset == 3 and target_column == 0)
                    and not (offset == 4
                        and target_column == GRID - 1)
                    and seen[next_index]
                    and (not goal or depth[next_index] < depth[goal]) then
                    goal = next_index
                end
            end
        end
        if not goal then
            message = "目标不可达。"
            present("fast")
            return true
        end
        local reversed = {}
        local cursor = goal
        while cursor and cursor ~= start_index do
            local r, c = row_col_of(cursor)
            reversed[#reversed + 1] = {row = r, column = c}
            cursor = prev[cursor]
        end
        local steps = {}
        for index = #reversed, 1, -1 do
            steps[#steps + 1] = reversed[index]
        end
        if stair then
            steps[#steps + 1] = {row = row, column = column}
        end
        if #steps == 0 then
            return false
        end
        fast_ops.walk = steps
        fast_ops.walk_at = 1
        fast_ops.walk_moving = false
        fast_ops.walk_msg = nil
        update_keys()
        audio_ops.timer_set("walk", 1)
        return true
    end

    fast_ops.walk_tick = function()
        local steps = fast_ops.walk
        local index = fast_ops.walk_at
        if not steps or not index
            or screen ~= "game" or overlay then
            fast_ops.cancel_walk()
            return
        end
        local step = steps[index]
        if not step then
            fast_ops.cancel_walk()
            fast_ops.tap = nil
            fast_ops.tapAt = -10000
            return
        end
        audio_ops.timer_clear("walk")
        if not fast_ops.walk_moving then
            fast_ops.walk_moving = true
            selected = nil
            draw_inspector()
            flush_rect("fast", ui.inspector_flush)
        end
        local before = capture_fast_view()
        local processed = 0
        local cursor = index
        local page_result = nil
        while steps[cursor] and processed < 2 do
            local current_step = steps[cursor]
            local dx = current_step.column - state.x
            local dy = current_step.row - state.y
            if math.abs(dx) + math.abs(dy) ~= 1 then
                fast_ops.cancel_walk(true)
                return
            end
            local result = attempt_move(dx, dy)
            if overlay and overlay.before == nil then
                overlay.before = before
            end
            local moved = not overlay
                and state.x == current_step.column
                and state.y == current_step.row
                and before.floor == state.floor
            if not moved then
                page_result = result
                break
            end
            processed = processed + 1
            cursor = cursor + 1
        end
        local floor_changed = page_result == "page"
            and not overlay and screen == "game"
        if floor_changed then
            cursor = cursor + 1
        end
        if page_result then
            if page_result == "fast" then
                present_move(before)
            elseif page_result ~= "none" then
                present(page_result)
            end
        elseif processed > 0 then
            present_move(before)
        end
        if page_result and not floor_changed then
            fast_ops.cancel_walk(true)
            fast_ops.tap = nil
            fast_ops.tapAt = -10000
            return
        end
        fast_ops.walk_at = cursor
        audio_ops.timer_set("walk", 900)
    end

    fast_ops.snap = capture_fast_view
    fast_ops.move = present_move
    fast_ops.full = maybe_full_refresh
    fast_ops.jump = auto_move_to
    fast_ops.leave = leave_overlay
end

present = function(mode)
    layout()
    update_keys()
    if mode == "modal" and overlay and ui.modal then
        draw_current()
        local region = box(
            ui.modal.x - 6,
            ui.modal.y - 6,
            ui.modal.w + 12,
            ui.modal.h + 12
        )
        if overlay.kind == "battle"
            and (overlay.phase == "victory"
                or overlay.phase == "defeat") then
            local wide = ui.landscape
                and math.min(860, ui.W - 60)
                or (ui.W - 20)
            local high = ui.landscape
                and math.min(590, ui.H - 40)
                or math.min(640, ui.H - 70)
            local old = centered_modal(wide, high)
            region = box(
                old.x - 6,
                old.y - 6,
                old.w + 12,
                old.h + 12
            )
        end
        flush_rect(
            "page",
            region
        )
        battle_ops.maybe_start_timer()
        audio_ops.sync()
        return
    end
    if mode == "fast" and screen == "game" and not overlay then
        draw_inspector()
        flush_rect("page", ui.inspector_flush)
        action_counter = action_counter + 1
        fast_ops.full()
        battle_ops.maybe_start_timer()
        audio_ops.sync()
        return
    end
    draw_current()
    gfx.flush("page")
    action_counter = 0
    battle_ops.maybe_start_timer()
    audio_ops.sync()
end

battle_ops.step = function()
    local battle = overlay
    if not battle or battle.kind ~= "battle" then
        return false
    end
    if battle.phase == "hero" then
        local critical = math.random(0, 199) <= battle.hero_lv
        local base_damage = math.max(
            0,
            battle.hero_atk - battle.monster.def
        )
        local damage = base_damage * (critical and 2 or 1)
        battle.monster_hp = math.max(0, battle.monster_hp - damage)
        battle.last_target = "monster"
        battle.last_damage = damage
        battle.last_critical = critical
        battle.last_event = critical
            and ("会心一击！造成 " .. damage .. " 伤害")
            or ("勇士造成 " .. damage .. " 伤害")
        if battle.monster_hp <= 0 then
            battle.phase = "victory"
            battle.last_event = "击败 " .. battle.monster.name
        else
            battle.phase = "monster"
        end
        return true
    elseif battle.phase == "monster" then
        local damage = math.max(
            0,
            battle.monster.atk - battle.hero_def
        )
        battle.hero_hp = math.max(0, battle.hero_hp - damage)
        battle.last_target = "hero"
        battle.last_damage = damage
        battle.last_critical = false
        if damage > 0 then
            battle.last_event = "怪物反击，勇士损失 " .. damage .. " 生命"
        else
            battle.last_event = "怪物反击，但未突破勇者防御"
        end
        if battle.hero_hp <= 0 then
            battle.phase = "defeat"
        else
            battle.phase = "hero"
            battle.round = battle.round + 1
        end
        return true
    end
    return false
end

battle_ops.tick = function()
    if screen ~= "game" or not overlay or overlay.kind ~= "battle" then
        battle_ops.stop_timer()
        return
    end
    battle_ops.stop_timer()
    local battle = overlay
    local previous_phase = battle.phase
    if not battle_ops.step() then
        battle_ops.stop_timer()
        return
    end
    local terminal = battle.phase == "victory" or battle.phase == "defeat"
    if battle.phase == "victory" then
        battle_ops.stop_timer()
        battle_ops.touch_paused = false
        audio_ops.burst("victory")
    elseif battle.phase == "defeat" then
        battle_ops.stop_timer()
        battle_ops.touch_paused = false
        audio_ops.burst("defeat")
    elseif previous_phase == "hero" then
        audio_ops.burst(battle.last_critical and "crit" or "attack")
    else
        audio_ops.burst("counter")
    end
    battle_ops.refreshes = battle_ops.refreshes + 1
    if terminal then
        present("modal")
    else
        battle_ops.refresh_progress()
        local refresh_steps = settings
            and settings.full_refresh_steps
            or FULL_REFRESH_STEPS
        if battle_ops.refreshes % refresh_steps == 0 then
            gfx.flush("full")
        end
        battle_ops.start_timer()
    end
end

battle_ops.hit_skip = function(x, y)
    local region = ui.battle_skip
    if not region then
        return false
    end
    local pad_x = 28
    local pad_y = 12
    return x >= region.x - pad_x
        and x <= region.x + region.w + pad_x
        and y >= region.y - pad_y
        and y <= region.y + region.h + pad_y
end

battle_ops.refresh_progress = function()
    layout()
    draw_current()
    local modal = ui.modal
    if not modal then
        return
    end
    local left = modal.x + 14
    local top = modal.y + 10
    local right = modal.x + modal.w - 14
    local bottom = ui.battle_log
        and (ui.battle_log.y + ui.battle_log.h + 4)
        or (modal.y + modal.h - 70)
    flush_rect(
        "fast",
        box(left, top, right - left, bottom - top)
    )
end

battle_ops.skip = function()
    if screen ~= "game" or not overlay or overlay.kind ~= "battle" then
        return
    end
    local battle = overlay
    if battle.phase ~= "hero" and battle.phase ~= "monster" then
        return
    end
    battle_ops.touch_paused = false
    battle_ops.stop_timer()
    audio_ops.burst("skip")
    local guard = 0
    while battle.phase == "hero" or battle.phase == "monster" do
        if not battle_ops.step() then
            break
        end
        guard = guard + 1
        if guard > 100002 then
            battle.phase = "defeat"
            break
        end
    end
    if battle.phase == "victory" then
        audio_ops.burst("victory")
    elseif battle.phase == "defeat" then
        audio_ops.burst("defeat")
    end
    present("modal")
end

battle_ops.advance = function()
    if not overlay then
        return
    end
    if overlay.kind == "battle_result" then
        local context = overlay
        audio_ops.burst("settle")
        fast_ops.leave(overlay.before, function()
            battle_ops.stop_timer()
            battle_ops.apply(context)
        end)
        return
    end
    if overlay.kind ~= "battle" then
        return
    end
    if overlay.phase == "victory" then
        overlay.phase = "reward"
        audio_ops.burst("reward")
        present("modal")
        return
    elseif overlay.phase == "reward" then
        local context = overlay
        audio_ops.burst("settle")
        fast_ops.leave(overlay.before, function()
            battle_ops.stop_timer()
            battle_ops.apply(context)
        end)
        return
    elseif overlay.phase == "defeat" then
        local monster = overlay.monster
        audio_ops.burst("settle")
        fast_ops.leave(overlay.before, function()
            battle_ops.stop_timer()
            message = "未能战胜" .. monster.name
                .. "，请提升实力后再来。"
        end)
    end
end

local function open_help()
    battle_ops.stop_timer()
    screen_before_help = screen
    if screen == "game" then
        last_ms = nil
    end
    overlay = nil
    screen = "help"
    present("page")
end

local function close_help()
    screen = screen_before_help
    if screen == "game" then
        last_ms = current_ms()
    end
    present("page")
end

local function return_home()
    battle_ops.stop_timer()
    if state then
        store_active_floor()
        persist()
    end
    overlay = nil
    selected = nil
    message = ""
    modal_note = ""
    screen = "home"
    last_ms = nil
    present("page")
end

local function start_new_game()
    battle_ops.stop_timer()
    state = new_state()
    saved_state = nil
    active_cells = static_cells(0)
    state.maps["0"] = encode_cells(active_cells)
    screen = "game"
    overlay = nil
    selected = nil
    modal_note = ""
    action_counter = 0
    last_ms = current_ms()
    message = floor_note(0)
    start_dialogue("opening", function()
        state.time = 0
        last_ms = current_ms()
    end, true)
    persist()
    present("page")
    audio_ops.delay_burst("enter_start")
end

fast_ops.slot_summary = function(slot)
    local saved
    if slot == 1 then
        saved = state or saved_state
    else
        local raw = fs.read(
            fast_ops.slot_path(slot) .. ".meta"
        )
        if raw then
            local ok, meta = pcall(json.decode, raw)
            if ok and type(meta) == "table" then
                saved = meta
            end
        end
    end
    if not saved then
        return nil
    end
    return {
        floor = safe_int(saved.floor, 0, 0, LAST_FLOOR),
        x = safe_int(saved.x, 5, 0, GRID - 1),
        y = safe_int(saved.y, 9, 0, GRID - 1),
        lv = safe_int(saved.lv, 1, 1, 1000000),
        hp = safe_int(saved.hp, 1000, 1, 1000000000),
        atk = safe_int(saved.atk, 10, 0, 100000000),
        def = safe_int(saved.def, 10, 0, 100000000),
        gold = safe_int(saved.gold, 0, 0, 100000000),
        exp = safe_int(saved.exp, 0, 0, 100000000),
        yk = safe_int(saved.yk, 0, 0, 100000),
        bk = safe_int(saved.bk, 0, 0, 100000),
        rk = safe_int(saved.rk, 0, 0, 100000),
        time = safe_int(saved.time, 0, 0, 1000000000),
        finished = saved.finished,
    }
end

fast_ops.open_save_list = function(mode)
    if state then
        persist()
        if collectgarbage then
            pcall(collectgarbage, "collect")
        end
    end
    overlay = {
        kind = "saves",
        mode = mode,
        slots = {
            fast_ops.slot_summary(1),
            fast_ops.slot_summary(2),
            fast_ops.slot_summary(3),
        },
        note = "",
    }
    present("page")
end

fast_ops.load_slot_game = function(slot)
    local loaded
    if slot == 1 then
        loaded = state or saved_state
    end
    if not loaded then
        if collectgarbage then
            pcall(collectgarbage, "collect")
        end
        loaded = load_saved_state(fast_ops.slot_path(slot))
    end
    if not loaded then
        return false
    end
    battle_ops.stop_timer()
    fast_ops.cancel_walk(true)
    fast_ops.tap = nil
    fast_ops.tapAt = -10000
    fast_ops.walk_touch = false
    fast_ops.walk_swipe = false
    state = loaded
    saved_state = nil
    active_cells = load_active_floor(state.floor)
    screen = "game"
    overlay = nil
    selected = nil
    modal_note = ""
    action_counter = 0
    last_ms = current_ms()
    message = slot == 1
        and "已继续当前进度。"
        or ("已将存档 " .. (slot - 1) .. " 载入为当前进度。")
    if slot > 1 then
        persist()
    end
    if collectgarbage then
        pcall(collectgarbage, "collect")
    end
    return true
end

local function confirm_new_game()
    overlay = {
        kind = "confirm",
        title = "重新开始",
        body = "当前进度会被覆盖。\n确定要从序章重新踏上魔塔吗？",
        callback = function()
            start_new_game()
        end,
    }
    present("page")
end

settings_ops.open = function()
    battle_ops.stop_timer()
    overlay = nil
    selected = nil
    settings_status = ""
    screen = "settings"
    present("page")
end

settings_ops.close = function()
    overlay = nil
    settings_status = ""
    screen = "home"
    present("page")
end

local function open_bestiary()
    if not state.flags.emblem then
        message = "尚未取得圣光徽，无法查看怪物图鉴。"
        present("fast")
        return
    end
    overlay = {
        kind = "bestiary",
        list = floor_monster_types(state.floor),
        page = 1,
    }
    present("modal")
end

local function open_jump()
    if not state.flags.compass then
        message = "尚未取得风之罗盘，无法进行楼层传送。"
        present("fast")
        return
    end
    overlay = {
        kind = "jump",
        page = 1,
    }
    present("modal")
end

local function close_info_overlay()
    local callback = overlay and overlay.callback
    local before = overlay and overlay.before
    fast_ops.leave(before, function()
        modal_note = ""
        if callback then
            callback()
        end
    end)
end

local function close_notice_overlay()
    if not overlay or overlay.kind ~= "notice" then
        return
    end
    local callback = overlay.callback
    local before = overlay.before
    fast_ops.leave(before, function()
        if callback then
            callback()
        end
    end)
end

local function advance_dialogue()
    if not overlay or overlay.kind ~= "dialogue" then
        return
    end
    if overlay.index < #overlay.pages then
        overlay.index = overlay.index + 1
        present("modal")
        return
    end
    local callback = overlay.callback
    local before = overlay.before
    fast_ops.leave(before, function()
        if callback then
            callback()
        end
    end)
end

local function skip_dialogue()
    if not overlay or overlay.kind ~= "dialogue" then
        return
    end
    overlay.index = #overlay.pages
    advance_dialogue()
end

local function advance_ending()
    if not overlay or overlay.kind ~= "ending" then
        return
    end
    if overlay.index < #overlay.pages then
        overlay.index = overlay.index + 1
        present("modal")
        return
    end
    overlay = nil
    start_new_game()
end

local function close_shop()
    fast_ops.leave(overlay and overlay.before, function()
        modal_note = ""
    end)
end

local function change_list_page(delta)
    if not overlay or not ui.list_total_pages then
        return
    end
    local next_page = overlay.page + delta
    if next_page >= 1 and next_page <= ui.list_total_pages then
        overlay.page = next_page
        present("modal")
    end
end

local function jump_to_floor(floor)
    if not state.visited[tostring(floor)] then
        return
    end
    enter_floor(floor, 97)
    overlay = nil
    message = "风之罗盘带你回到了" .. floor_label(floor) .. "。"
    persist()
    present("page")
end

local function move_direction(direction)
    if screen ~= "game" or overlay then
        return
    end
    local before = fast_ops.snap()
    local result
    if direction == "up" then
        result = attempt_move(0, -1)
    elseif direction == "down" then
        result = attempt_move(0, 1)
    elseif direction == "left" then
        result = attempt_move(-1, 0)
    elseif direction == "right" then
        result = attempt_move(1, 0)
    end
    if overlay and overlay.before == nil then
        overlay.before = before
    end
    if result == "fast" then
        fast_ops.move(before)
    elseif result and result ~= "none" then
        present(result)
    end
end

local function board_cell_at(x, y)
    if not contains(ui.board, x, y) then
        return nil
    end
    local column = math.floor((x - ui.board.x) / STRIDE)
    local row = math.floor((y - ui.board.y) / STRIDE)
    if row < 0 or row >= GRID or column < 0 or column >= GRID then
        return nil
    end
    return row, column
end

local function hit_at(x, y)
    if overlay then
        if overlay.kind == "dialogue" then
            if ui.modal_secondary and contains(ui.modal_secondary, x, y) then
                return "dialogue_skip"
            end
            if contains(ui.modal, x, y) then
                return "dialogue_next"
            end
            return nil
        elseif overlay.kind == "battle_result" then
            if (ui.modal_close and contains(ui.modal_close, x, y))
                or contains(ui.modal, x, y) then
                return "battle_next"
            end
            return nil
        elseif overlay.kind == "info" then
            if ui.modal_close and contains(ui.modal_close, x, y) then
                return "info_close"
            end
            if contains(ui.modal, x, y) then
                return "info_close"
            end
            return nil
        elseif overlay.kind == "notice" then
            if contains(ui.modal, x, y) then
                return "notice_close"
            end
            return nil
        elseif overlay.kind == "battle" then
            if overlay.phase == "hero" or overlay.phase == "monster" then
                if battle_ops.hit_skip(x, y) then
                    return "battle_skip"
                end
            else
                if ui.modal_primary
                    and contains(ui.modal_primary, x, y) then
                    return "battle_next"
                end
                if contains(ui.modal, x, y) then
                    return "battle_next"
                end
            end
            return nil
        elseif overlay.kind == "shop" then
            for index, region in ipairs(ui.shop_options or {}) do
                if contains(region, x, y) then
                    return "shop:" .. index
                end
            end
            if ui.shop_leave and contains(ui.shop_leave, x, y) then
                return "shop_leave"
            end
            return nil
        elseif overlay.kind == "confirm" then
            if ui.modal_secondary and contains(ui.modal_secondary, x, y) then
                return "confirm_no"
            elseif ui.modal_primary and contains(ui.modal_primary, x, y) then
                return "confirm_yes"
            end
            return nil
        elseif overlay.kind == "menu" then
            if contains(ui.menu_buttons[1], x, y) then
                return "menu_save"
            elseif contains(ui.menu_buttons[2], x, y) then
                return "menu_load"
            elseif contains(ui.menu_buttons[3], x, y) then
                return "menu_help"
            elseif contains(ui.menu_buttons[4], x, y) then
                return "menu_home"
            end
            return nil
        elseif overlay.kind == "saves" then
            for slot = 1, 3 do
                if contains(ui.save_slots[slot], x, y) then
                    return "save_slot:" .. slot
                end
            end
            if ui.saves_close and contains(ui.saves_close, x, y) then
                return "saves_close"
            end
            return nil
        elseif overlay.kind == "bestiary" or overlay.kind == "jump" then
            if ui.list_close and contains(ui.list_close, x, y) then
                return "list_close"
            elseif ui.list_prev and contains(ui.list_prev, x, y) then
                return "list_prev"
            elseif ui.list_next and contains(ui.list_next, x, y) then
                return "list_next"
            end
            if overlay.kind == "jump" then
                for _, item in ipairs(ui.jump_cells or {}) do
                    if contains(item.box, x, y) then
                        return "jump:" .. item.floor
                    end
                end
            end
            return nil
        elseif overlay.kind == "ending" then
            if ui.modal_secondary and contains(ui.modal_secondary, x, y) then
                return "ending_home"
            elseif ui.modal_primary and contains(ui.modal_primary, x, y) then
                return "ending_next"
            elseif contains(ui.modal, x, y) then
                return "ending_next"
            end
            return nil
        end
    end
    if screen == "home" then
        if ui.home_primary and contains(ui.home_primary, x, y) then
            return "home_primary"
        elseif ui.home_secondary and contains(ui.home_secondary, x, y) then
            return "home_secondary"
        elseif ui.home_help and contains(ui.home_help, x, y) then
            return "home_help"
        elseif ui.home_settings and contains(ui.home_settings, x, y) then
            return "home_settings"
        end
        return nil
    elseif screen == "settings" then
        if ui.settings_back and contains(ui.settings_back, x, y) then
            return "settings_back"
        elseif contains(ui.settings_auto, x, y) then
            return "settings_auto"
        elseif contains(ui.settings_bgm, x, y) then
            return "settings_bgm"
        elseif contains(ui.settings_sound, x, y) then
            return "settings_sound"
        elseif contains(ui.settings_hint, x, y) then
            return "settings_hint"
        elseif contains(ui.settings_item_popup, x, y) then
            return "settings_item_popup"
        elseif contains(ui.settings_result, x, y) then
            return "settings_result"
        end
        for index, region in ipairs(ui.settings_speed) do
            if contains(region, x, y) then
                return "settings_speed:" .. index
            end
        end
        for index, region in ipairs(ui.settings_refresh) do
            if contains(region, x, y) then
                return "settings_refresh:" .. index
            end
        end
        return nil
    elseif screen == "help" then
        if ui.help_back and contains(ui.help_back, x, y) then
            return "help_back"
        end
        return nil
    end
    if ui.utility_buttons and contains(ui.utility_buttons[1], x, y) then
        return "act:bestiary"
    elseif ui.utility_buttons and contains(ui.utility_buttons[2], x, y) then
        return "act:jump"
    end
    local row, column = board_cell_at(x, y)
    if row then
        return "tile:" .. row .. ":" .. column
    end
    return nil
end

local function activate(id)
    if not id then
        return
    end
    if id:sub(1, 5) == "move:" then
        move_direction(id:sub(6))
        return
    elseif id == "game_back" or id == "act:title" then
        return_home()
        return
    elseif id == "game_help" or id == "act:help" then
        open_help()
        return
    elseif id == "act:bestiary" then
        open_bestiary()
        return
    elseif id == "act:jump" then
        open_jump()
        return
    elseif id:sub(1, 5) == "tile:" then
        local _, _, row_text, column_text = id:find("^tile:(%d+):(%d+)$")
        if row_text then
            set_selected(tonumber(row_text), tonumber(column_text))
            present("fast")
        end
        return
    elseif id == "help_back" then
        close_help()
        return
    elseif id == "home_help" then
        open_help()
        return
    elseif id == "home_settings" then
        settings_ops.open()
        return
    elseif id == "home_primary" then
        if state and not state.finished then
            fast_ops.open_save_list("load")
        elseif saved_state and not saved_state.finished then
            fast_ops.open_save_list("load")
        else
            start_new_game()
        end
        return
    elseif id == "home_secondary" then
        if has_progress() then
            confirm_new_game()
        else
            open_help()
        end
        return
    elseif id == "settings_back" then
        settings_ops.close()
        return
    elseif id == "settings_auto" then
        settings.auto_skip_battle = not settings.auto_skip_battle
        settings_status = settings.auto_skip_battle
            and "已开启自动跳过战斗。"
            or "已关闭自动跳过战斗。"
        settings_ops.save()
        present("page")
        return
    elseif id == "settings_sound" then
        settings.sound = not settings.sound
        settings_status = settings.sound
            and "应用音效已开启。"
            or "应用音效已关闭。"
        if settings.sound then
            audio_ops.sfx("ui")
        else
            audio_ops.stop()
        end
        settings_ops.save()
        present("page")
        return
    elseif id == "settings_bgm" then
        settings.bgm = not settings.bgm
        settings_status = settings.bgm
            and "首页背景音乐已开启。"
            or "首页背景音乐已关闭。"
        audio_ops.sfx("ui")
        settings_ops.save()
        present("page")
        return
    elseif id == "settings_hint" then
        settings.gesture_hint = not settings.gesture_hint
        settings_status = settings.gesture_hint
            and "操作手势提示已开启。"
            or "操作手势提示已关闭。"
        settings_ops.save()
        present("page")
        return
    elseif id == "settings_item_popup" then
        settings.item_popup = not settings.item_popup
        settings_status = settings.item_popup
            and "拾取物品弹窗已开启。"
            or "拾取物品弹窗已关闭，仅在提示区显示。"
        settings_ops.save()
        present("page")
        return
    elseif id == "settings_result" then
        settings.auto_skip_result = not settings.auto_skip_result
        settings_status = settings.auto_skip_result
            and "自动跳过后显示结算弹窗已开启。"
            or "自动跳过后显示结算弹窗已关闭。"
        settings_ops.save()
        present("page")
        return
    elseif id:sub(1, 14) == "settings_speed" then
        local index = tonumber(id:sub(16))
        if index then
            settings.battle_speed = index == 2 and "fast" or "normal"
            settings_status = settings.battle_speed == "fast"
                and "战斗节奏已设为快速。"
                or "战斗节奏已设为标准。"
            settings_ops.save()
            present("page")
        end
        return
    elseif id:sub(1, 17) == "settings_refresh:" then
        local index = tonumber(id:sub(18))
        local value = index and settings_ops.refresh_values[index]
        if value then
            settings.full_refresh_steps = value
            settings_status = "清残影间隔已设为 " .. value .. " 步。"
            settings_ops.save()
            present("page")
        end
        return
    end
    if not overlay then
        return
    end
    if id == "menu_save" then
        fast_ops.open_save_list("save")
    elseif id == "menu_load" then
        fast_ops.open_save_list("load")
    elseif id == "menu_help" then
        open_help()
    elseif id == "menu_home" then
        return_home()
    elseif id == "saves_close" then
        overlay = nil
        present("page")
    elseif id:sub(1, 10) == "save_slot:" then
        local slot = tonumber(id:sub(11))
        if slot and overlay.kind == "saves" then
            if overlay.mode == "save" then
                if slot == 1 then
                    overlay.note =
                        "当前进度会自动保存，请选择存档 1 或存档 2。"
                    present("page")
                elseif persist(fast_ops.slot_path(slot)) then
                    fast_ops.write_slot_summary(slot)
                    if collectgarbage then
                        pcall(collectgarbage, "collect")
                    end
                    overlay = nil
                    message = "已保存到存档 " .. (slot - 1) .. "。"
                    present("page")
                else
                    overlay.note = "保存失败，请重试。"
                    present("page")
                end
            elseif fast_ops.load_slot_game(slot) then
                present("page")
                audio_ops.delay_burst("enter_continue")
            else
                overlay.note =
                    "存档 " .. (slot - 1) .. " 还没有保存进度。"
                present("page")
            end
        end
    elseif id == "dialogue_next" then
        advance_dialogue()
    elseif id == "dialogue_skip" then
        skip_dialogue()
    elseif id == "info_close" then
        close_info_overlay()
    elseif id == "notice_close" then
        close_notice_overlay()
    elseif id == "battle_next" then
        battle_ops.advance()
    elseif id == "battle_skip" then
        battle_ops.skip()
    elseif id == "shop_leave" then
        close_shop()
    elseif id:sub(1, 5) == "shop:" then
        local index = tonumber(id:sub(6))
        if index then
            local mode = buy_shop(index)
            if mode == "close" then
                fast_ops.leave(overlay and overlay.before, function()
                    modal_note = ""
                end)
            else
                present(mode)
            end
        end
    elseif id == "confirm_no" then
        overlay = nil
        present("page")
    elseif id == "confirm_yes" then
        local callback = overlay.callback
        overlay = nil
        if callback then
            callback()
        end
        present("page")
        return
    elseif id == "list_close" then
        fast_ops.leave(overlay and overlay.before)
    elseif id == "list_prev" then
        change_list_page(-1)
    elseif id == "list_next" then
        change_list_page(1)
    elseif id:sub(1, 5) == "jump:" then
        jump_to_floor(tonumber(id:sub(6)))
    elseif id == "ending_home" then
        return_home()
    elseif id == "ending_next" then
        advance_ending()
    end
end

local function gesture_move(direction, source)
    if screen ~= "game" or overlay then
        return
    end
    if fast_ops.walk_input_ignored("swipe") then
        return
    end
    local now = current_ms()
    if now - fast_ops.rawAt < 120
        or now - fast_ops.rawTouchAt < 120 then
        return
    end
    if source == "raw" then
        fast_ops.rawAt = now
    else
        fast_ops.rawTouchAt = now
    end
    fast_ops.cancel_walk()
    fast_ops.tap = nil
    move_direction(direction)
end

local function handle_physical_left()
    if overlay then
        if overlay.kind == "dialogue" then
            skip_dialogue()
        elseif overlay.kind == "menu" then
            overlay = nil
            present("page")
        elseif overlay.kind == "saves" then
            overlay = nil
            present("page")
        elseif overlay.kind == "ending" then
            return_home()
        elseif overlay.kind == "info" then
            close_info_overlay()
        elseif overlay.kind == "notice" then
            close_notice_overlay()
        elseif overlay.kind == "shop" then
            close_shop()
        elseif overlay.kind == "confirm" then
            overlay = nil
            present("page")
        elseif overlay.kind == "bestiary" or overlay.kind == "jump" then
            fast_ops.leave(overlay.before)
        end
        return
    end
    if screen == "home" then
        if sys.exit then
            pcall(sys.exit)
        end
    elseif screen == "settings" then
        settings_ops.close()
    elseif screen == "help" then
        close_help()
    elseif screen == "game" then
        return_home()
    end
end

local function handle_physical_right()
    if overlay then
        if overlay.kind == "dialogue" then
            advance_dialogue()
        elseif overlay.kind == "info" then
            close_info_overlay()
        elseif overlay.kind == "notice" then
            close_notice_overlay()
        elseif overlay.kind == "battle" then
            if overlay.phase == "hero" or overlay.phase == "monster" then
                battle_ops.skip()
            else
                battle_ops.advance()
            end
        elseif overlay.kind == "battle_result" then
            battle_ops.advance()
        elseif overlay.kind == "shop" then
            close_shop()
        elseif overlay.kind == "confirm" then
            local callback = overlay.callback
            overlay = nil
            if callback then
                callback()
            end
            present("page")
        elseif overlay.kind == "bestiary" or overlay.kind == "jump" then
            if overlay.page < (ui.list_total_pages or 1) then
                change_list_page(1)
            else
                fast_ops.leave(overlay.before)
            end
        elseif overlay.kind == "ending" then
            advance_ending()
        end
        return
    end
    if screen == "home" then
        activate("home_primary")
    elseif screen == "game" then
        fast_ops.tap = nil
        fast_ops.tapAt = -10000
        selected = nil
        overlay = {kind = "menu"}
        present("page")
    end
end

function on_init()
    audio_ops.timer_clear()
    audio_ops.sequence = nil
    audio_ops.sequence_at = 1
    audio_ops.index = 1
    battle_ops.stop_timer()
    fast_ops.tap = nil
    fast_ops.tapAt = -10000
    fast_ops.rawAt = -10000
    fast_ops.rawTouchAt = -10000
    fast_ops.walk = nil
    fast_ops.walk_at = nil
    fast_ops.walk_moving = nil
    fast_ops.walk_msg = nil
    fast_ops.walk_touch = false
    fast_ops.walk_swipe = false
    math.randomseed(math.floor(current_ms()) % 2147483647)
    settings = settings_ops.load()
    saved_state = load_saved_state()
    state = nil
    active_cells = nil
    screen = "home"
    overlay = nil
    selected = nil
    message = ""
    modal_note = ""
    last_ms = nil
    screen_before_help = "home"
    fast_ops.save_dirty = false
    fast_ops.save_dirty_at = nil
    if sys.drag_mode then
        pcall(sys.drag_mode, false)
    end
    layout()
    update_keys()
    audio_ops.sync()
end

function on_draw()
    layout()
    update_keys()
    draw_current()
end

function on_touch(ev, x, y)
    layout()
    local tap_candidate = false
    if screen == "game" and not overlay and fast_ops.walk then
        if ev == "down" then
            local row, column = board_cell_at(x, y)
            if row then
                local tile = active_cells[index_of(row, column)] or 0
                if tile == 0 or tile == 13 or tile == 14
                    or tile == 97 or tile == 98 or tile == 99 then
                    tap_candidate = true
                    fast_ops.walk_touch = true
                end
            end
        elseif (ev == "move" or ev == "up")
            and press_id and fast_ops.walk_touch then
            tap_candidate = true
        end
    end
    local ignored = screen == "game" and not overlay
        and not tap_candidate
        and fast_ops.walk_input_ignored(ev)
    if ignored then
        press_id = nil
        touch_start = nil
        return
    end
    if screen == "game" and overlay then
        tick_time()
    end
    local battle_active = screen == "game"
        and overlay
        and overlay.kind == "battle"
        and (overlay.phase == "hero" or overlay.phase == "monster")
    if ev == "down" then
        local id = hit_at(x, y)
        if fast_ops.walk
            and (not id or fast_ops.tap ~= id)
            and not tap_candidate then
            fast_ops.cancel_walk()
        end
        if battle_active then
            battle_ops.touch_paused = true
            battle_ops.paused_at = current_ms()
        end
        if id == "battle_skip" then
            battle_ops.touch_paused = false
            press_id = nil
            touch_start = nil
            activate("battle_skip")
            return
        end
        press_id = id
        local can_swipe = screen == "game" and not overlay
            and (not id or id:sub(1, 5) == "tile:")
        touch_start = {
            x = x,
            y = y,
            can_swipe = can_swipe,
        }
        return
    elseif ev == "move" then
        return
    elseif ev ~= "up" then
        return
    end
    local start = touch_start
    touch_start = nil
    local pressed = press_id
    press_id = nil
    local confirm_tap = tap_candidate
    if start and start.can_swipe then
        local dx = x - start.x
        local dy = y - start.y
        if math.abs(dx) >= 28 or math.abs(dy) >= 28 then
            local direction
            if math.abs(dx) > math.abs(dy) then
                direction = dx > 0 and "right" or "left"
            else
                direction = dy > 0 and "down" or "up"
            end
            gesture_move(direction, "touch")
            return
        end
    end
    if pressed and hit_at(x, y) == pressed then
        if pressed:sub(1, 5) == "tile:" then
            local _, _, row_text, column_text =
                pressed:find("^tile:(%d+):(%d+)$")
            local now = current_ms()
            local row = row_text and tonumber(row_text) or nil
            local column = column_text and tonumber(column_text) or nil
            if fast_ops.tap == pressed and confirm_tap then
                fast_ops.tap = nil
                fast_ops.tapAt = -10000
                fast_ops.cancel_walk()
                fast_ops.walk_touch = false
                fast_ops.walk_swipe = false
                if row and column then
                    fast_ops.jump(row, column)
                end
            else
                fast_ops.tap = pressed
                fast_ops.tapAt = now
                tick_time()
                if row and column
                    and fast_ops.begin_walk(row, column) then
                    return
                end
                activate(pressed)
            end
            return
        end
    end
    fast_ops.tap = nil
    local skip_now = false
    if pressed and hit_at(x, y) == pressed then
        if pressed == "battle_skip" then
            skip_now = true
        else
            if screen == "game" then
                tick_time()
            end
            activate(pressed)
            return
        end
    elseif not start and not pressed and battle_active
        and battle_ops.hit_skip(x, y) then
        skip_now = true
    end
    if skip_now then
        battle_ops.touch_paused = false
        activate("battle_skip")
        return
    end
    if battle_ops.touch_paused then
        battle_ops.touch_paused = false
    end
    if screen == "game" then
        tick_time()
    end
end

function on_swipe(dir)
    if type(dir) ~= "number" then
        return
    end
    gesture_move(dir < 0 and "right" or "left", "raw")
end

function on_vswipe(dir)
    if type(dir) ~= "number" then
        return
    end
    gesture_move(dir < 0 and "up" or "down", "raw")
end

function on_key(key)
    layout()
    local left_key, right_key = 0, 2
    if ui.landscape then
        left_key, right_key = 2, 0
    end
    if key == right_key and fast_ops.walk then
        fast_ops.cancel_walk()
        fast_ops.walk_touch = false
        fast_ops.walk_swipe = false
        return
    end
    if fast_ops.walk then
        fast_ops.cancel_walk(true)
    end
    fast_ops.walk_touch = false
    fast_ops.walk_swipe = false
    if screen == "game" then
        tick_time()
    end
    if key == left_key then
        handle_physical_left()
    elseif key == right_key then
        handle_physical_right()
    end
end

function on_timer()
    if audio_ops.timer_owner == "transition" then
        local name = audio_ops.pending_burst
        audio_ops.pending_burst = nil
        audio_ops.timer_clear("transition")
        if name then
            audio_ops.burst(name)
        end
        return
    end
    if fast_ops.walk then
        fast_ops.walk_tick()
        return
    end
    if battle_ops.touch_paused then
        local elapsed = current_ms() - (battle_ops.paused_at or 0)
        if elapsed < 1200 then
            return
        end
        battle_ops.touch_paused = false
    end
    if screen == "game" and overlay and overlay.kind == "battle"
        and (overlay.phase == "hero" or overlay.phase == "monster") then
        battle_ops.tick()
        return
    end
    if audio_ops.timer_owner == "music"
        or audio_ops.timer_owner == "sfx" then
        audio_ops.tick()
        return
    end
    battle_ops.stop_timer()
end

function on_wake()
    fast_ops.tap = nil
    last_ms = current_ms()
    layout()
    update_keys()
    refresh_page()
    if fast_ops.walk then
        audio_ops.timer_set("walk", 900)
        return
    end
    if overlay and overlay.kind == "battle"
        and (overlay.phase == "hero" or overlay.phase == "monster") then
        battle_ops.start_timer()
        return
    end
    audio_ops.resume_after_wake()
end

function on_exit()
    battle_ops.awaiting_start = false
    audio_ops.timer_clear()
    audio_ops.stop()
    fast_ops.tap = nil
    fast_ops.walk = nil
    fast_ops.walk_at = nil
    fast_ops.walk_moving = nil
    fast_ops.walk_msg = nil
    fast_ops.walk_touch = false
    fast_ops.walk_swipe = false
    if state then
        store_active_floor()
        persist()
    end
    if sys.drag_mode then
        pcall(sys.drag_mode, false)
    end
end

return {
    debug_layout = function()
        layout()
        return ui
    end,
    debug_state = function()
        return state, screen, overlay
    end,
    debug_settings = function()
        return settings
    end,
    debug_audio = function()
        return {
            timer = audio_ops.timer_owner,
            step = audio_ops.index,
            sequence = audio_ops.sequence ~= nil,
        }
    end,
    debug_enter = function(floor, column, row)
        if not state then
            return nil
        end
        battle_ops.stop_timer()
        store_active_floor()
        state.floor = floor
        active_cells = load_active_floor(floor)
        state.visited[tostring(floor)] = true
        state.x = column
        state.y = row
        overlay = nil
        selected = nil
        screen = "game"
        message = floor_note(floor)
        layout()
        return active_cells
    end,
    debug_cells = function()
        return active_cells
    end,
}
