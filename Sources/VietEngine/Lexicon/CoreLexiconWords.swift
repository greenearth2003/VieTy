/// Hand-written for this project, see docs/engine-spec.md section 11 for how the words were chosen.
/// A test compares these lists with the specification.
enum CoreLexiconWords {
    /// `.english`: the Vietnamese form is rare as a word on its own.
    static let english = """
        the of is if or us his her here how row see sees seem seems seen soon room rooms door doors down towns
        days says pays does dose loser nose hose those chose horse sore tore ore lore chore hoes test most cost
        past post vest dust burst born horn porn torn thorn norm term terms perm harm charm darn burn turn turns
        urn pair poor peer honor major donor liar loans boar roar soar oar beers cheer cheers meets troops hoops
        roofs boom loom doom runs guns sins puts dots bots ops pops tips trips maps pips pups rows lows queue
        queues ox ex aux er sirs u23 top5 was war won wow away dawn isn' didn' doesn' hasn' CO2 O2 AR ASAP ASR
        DDR DDoS EOS GIS IR NAS OS POS SAS SOS USA UX ux pos exe paris mary lisa laura pixar nora rosa luis kira
        doris lars marx chosen taxi taxis visa visas sofa sofas virus reset param params manga mama gas axis
        refs defs vars gifs chown cons reps mins norms chairs momo dir par roas los i3 i5 top1 w/ VAR CORS ECS
        EMS SES ES SO2 NO2 Su24 Su25 Su27 Su34 Su35 Su57
        wrong wrongs worst worn worm worms wars sworn wax dwarf
        """

    /// Raw keys win unless the last word was Vietnamese.
    static let preferEnglish = """
        per this as has list mix tax box sax low too tree trees roof var def ref bus host lost sets pest pee
        town gown vow now arm nor chest rays air sir bits lets chops cops docs guts hips lays toes tops traps
        lips laps gaps yr co2 o2 must best rest trust toast boost roost lust dorm hero corn lose keeps deer owns
        ax sons ere os rar gary dora lois chats secs
        """

    /// Raw keys win only in code or inside an English phrase.
    static let preferVietnamese = """
        car cars been own last its max hair chair tar moon noon queen teen teens bee beef cow bow tow chef thus
        quest rust cats hats bats mats nets nuts vans bans songs deps lair moor boon loon hens pens dens bays
        hays roots loops cuts hits cups caps cans lots boots chips six bar char beer lens tee bust cast mast
        nest bees boo barn hast maxi asp lungs Too Secs gif conf es w lama cocos
        tapas locos
        """

    /// The Vietnamese form is so common that English never wins.
    static let vietnamese = """
        coo loo moo beeps vows cows ow cos sex mow sow dos hos mas mos
        """

    /// Keys, then the words after which they are always English.
    static let englishAfter = """
        bus: xe vé đón trạm bến tuyến chuyến đi
        bar: quán quầy đi vào
        list: gửi cái xem bảng lập lên file
        mix: cách tự phối bản nhạc để biết dễ hãy
        tax: trả thuế khai nộp hoàn tính phí trừ trước sau chưa gồm
        sax: kèn thổi chơi tiếng
        too: me
        A1 A2 A3: lớp khối phòng nhà khu tòa toà tháp block lô dãy tầng cổng cửa ghế bàn hàng ô cột bảng nhóm hạng bằng loại mẫu mã số giấy khổ cỡ size tuyến đường độ án đề câu bài vitamin galaxy audi
        """

    /// English words without a verdict of their own.
    static let listedEnglish = """
        off offer offers offered offering office offices officer officers official officially offline offset
        offsets offside offshore coffee coffees toffee traffic effect effects effective effort efforts efficient
        efficiency affair affairs affect affects afford affiliate buffer buffers buffet buffalo suffer suffix
        suffixes puff cuff diff diffs differ different difference differences difficult difficulty diffuse
        traffics muffin raffle baffle giraffe sufficient chauffeur caffeine pass passed passes passing passage
        passenger passengers passion passive passport password passwords mass masses massive massage message
        messages messaging messenger mess messy miss missed misses missing mission missions missile less lesson
        lessons lesser loss losses lasso boss bosses bossy toss tosses kiss kisses kissed moss bass gossip
        assert asserts assertion assess assessment asset assets assign assigned assignment assist assistant
        assistance associate association assume assumed assumption assure assemble assembly assault possible
        possibly possibility possess possession necessary necessarily necessity essay essential essence session
        sessions issue issues issued tissue tissues dessert desserts assassin vessel tassel arrow arrows array
        arrays arrange arranged arrangement arrest arrested arrive arrived arrives arriving arrival barrel
        barrier barriers carry carried carries carrier carriers carrying carrot carrots marry married marriage
        merry sorry hurry curry cherry berry terry harry correct corrected correction correctly corridor corrupt
        corruption correspond current currently currency narrow narrator narrative error errors terror terrorist
        horror horrible terrible terrific terrain territory mirror mirrors borrow borrowed tomorrow sorrow
        surround surrounding torrent irregular irrelevant irritate hurricane parrot quarrel daddy tests lists
        costs hosts posts rests nests pests trusts lasts chests casts toasts boosts cheese cheeses defense
        defend defends defender defer senses horses nurses uses basis oasis disaster theses testes cosmos
        reference references refer refers resets referral detest deeper keeper keepers beeper deepest deepen
        esteem serene veneer teepee there these theme themes did dad dads deed deeds papa data mongo bongo mono
        homo dodo dojo torso photo photos arms turf surf serf hers bars tiara aura lexer queer moron verse terse
        dense tense sense nurse diarrhea pajama pajamas refuse reuse defuse www asus barry carrie cassie garrett
        harris harrison larry marissa missy morris murray nissan perry pierre ross russell russia russian
        russians tiffany affected affection arrangements assuming associated coffin differently essentially gasp
        gasps kissing losers loses messed messing offended offense offensive officials pieces referring seemed
        suffered suffering surrender surrounded terribly terrified terrorists versus irr curr deepseek wifi errno
        cassandra offboard offboarding passcode passcodes swiss
        """

    /// Words that start an English phrase.
    static let englishFunctionWords = """
        the is are was were been has have had does did of at by for from with and or not it its he she they we
        you i my your his her our their this that these those there what when where who how why which will would
        could should if but into about
        """

    /// Words without marks that show the sentence is Vietnamese.
    static let plainVietnamese = """
        anh em cho khi nhau trong theo sau xem xin nghe nhanh ngay quen chung trung khoan tay mua xong chia ta
        con sao ra ai tin hay tao bao qua quan hai xe cha nay gia quay vui gian sinh trai kia tra thay mang xa
        coi cao sai kinh mau tinh khu danh tranh hy ngon thanh nguy phim giao ngu hoa tham mong trang phi suy
        vua nghi quanh ghi ly binh cung khai chim nha phong xanh xinh khoa truy thua thang quy ngoan xung vai
        giam kho phu trao canh treo tuy bia ngang doanh
        """
}
