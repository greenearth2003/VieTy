/// The rime and onset tables of spec section 12. Strings are toneless and lower case, with marks.
enum SyllableTables {
    static let onsets = [""] + words("b c ch d đ g gh gi h k kh l m n ng ngh nh p ph qu r s t th tr v x")
    static let informalOnsets = ["z", "dz"]

    static let plainRimes = words("""
        a ac ach ai am an ang anh ao ap at au ay
        ăc ăm ăn ăng ăp ăt
        âc âm ân âng âp ât âu ây
        e ec em en eng eo ep et
        ê êch êm ên ênh êp êt êu
        i ia ich im in inh ip it iu iêc iêm iên iêng iêp iêt iêu
        o oc oi om on ong op ot ooc oong
        ô ôc ôi ôm ôn ông ôp ôt
        ơ ơi ơm ơn ơp ơt
        u ua uc ui um un ung up ut uôc uôi uôm uôn uông uôt
        ư ưa ưc ưi ưm ưn ưng ưt ưu ươc ươi ươm ươn ương ươp ươt ươu
        y
        """)

    static let glideRimes = words("""
        oa oac oach oai oam oan oang oanh oao oap oat oay
        oăc oăm oăn oăng oăt oe oen oeo oet
        uân uâng uât uây uê uêch uên uênh uêt uêu
        uy uya uych uyn uynh uyp uyt uyu uyên uyêt
        """)

    static let initialYRimes = words("yêm yên yêng yêt yêu")

    static let quRimes = words("""
        a ac ach ai an ang anh ao ap at au ay ăc ăm ăn ăng ăp ăt âc ân âng ât ây âu
        e en eo et ê ên êch ênh êt êu ơ ơi ơn ơt y ych ynh yt yn yên yêt i it in ôc
        """)

    static let onsetsBeforeFrontRimes: Set<String> = ["gh", "ngh", "k"]
    static let onsetsBeforeBackRimes: Set<String> = ["c", "g", "ng"]
    static let onsetsBeforeY = Set([""] + words("h k l m s t th v"))
    static let onsetsBeforeGlide = Set([""] + words("ch d đ h kh l n ng nh s t th tr x"))

    /// Open uơ forms, gì, gìn, giếng, loan words and names.
    static let exceptions = words("""
        uơ huơ khuơ thuơ gi gin giêng giêc kan kông goa boa voa roa voan gioăng buyt phuy ruy krông buk đăk lăk păk
        """)

    static func syllables(informalOnsets: Bool) -> Set<String> {
        var result = Set(exceptions)
        for onset in onsets where onset != "qu" {
            for rime in plainRimes where allows(onset: onset, plainRime: rime) { result.insert(onset + rime) }
            if onsetsBeforeGlide.contains(onset) {
                for rime in glideRimes { result.insert(onset + rime) }
            }
        }
        result.formUnion(initialYRimes)
        for rime in quRimes { result.insert("qu" + rime) }
        if informalOnsets {
            for onset in self.informalOnsets {
                for rime in plainRimes where rime != "y" { result.insert(onset + rime) }
            }
        }
        return result
    }

    private static func allows(onset: String, plainRime rime: String) -> Bool {
        if rime == "y" { return onsetsBeforeY.contains(onset) }
        let first = rime.first!
        let isFront = "eêiy".contains(first)
        if onsetsBeforeFrontRimes.contains(onset) { return isFront }
        if onsetsBeforeBackRimes.contains(onset) { return !isFront }
        if onset == "gi" { return first != "i" }
        if onset.isEmpty { return !rime.hasPrefix("iê") }
        return true
    }

    private static func words(_ list: String) -> [String] {
        list.split(whereSeparator: \.isWhitespace).map(String.init)
    }
}
