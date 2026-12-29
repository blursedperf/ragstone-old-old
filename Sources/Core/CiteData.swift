import Foundation

/// What the AGLC has settled, for its rules to look things up in. Only what is sure is listed, so that nothing right
/// is marked as wrong because a list guessed.
enum CiteData {
    /// Written after the title of an Act (r 3.1.3).
    static let jurisdictions = [
        "Cth", "NSW", "Vic", "Qld", "WA", "SA", "Tas", "ACT", "NT", "Norfolk Island", "NZ", "UK", "Imp", "Can", "US",
        "Ire", "Sing", "Malaysia", "South Africa",
    ]

    static let jurisdictionFixes = [
        "Commonwealth": "Cth", "Cwlth": "Cth", "C'th": "Cth", "New South Wales": "NSW", "N.S.W.": "NSW",
        "Victoria": "Vic", "Vict": "Vic", "Queensland": "Qld", "Qld.": "Qld", "Western Australia": "WA",
        "W.A.": "WA", "South Australia": "SA", "S.A.": "SA", "Tasmania": "Tas",
        "Australian Capital Territory": "ACT", "A.C.T.": "ACT", "Northern Territory": "NT", "N.T.": "NT",
        "New Zealand": "NZ", "United Kingdom": "UK",
    ]

    /// The courts of medium neutral citations (r 2.3.1). Where a report series would be, one of these makes it one.
    static let courts: Set<String> = [
        "HCA", "HCASL", "HCATrans", "FCA", "FCAFC", "FamCA", "FamCAFC", "FCCA", "FMCA", "FedCFamC1A", "FedCFamC1F",
        "FedCFamC2F", "FedCFamC2G", "AATA", "ARTA", "FWC", "FWCFB", "NNTTA", "IRCA", "ACompT", "ACopyT", "APO",
        "NSWSC", "NSWCA", "NSWCCA", "NSWLEC", "NSWIRComm", "NSWDC", "NSWLC", "NSWCATAD", "NSWCATAP", "NSWCATCD",
        "NSWCATGD", "NSWCATOD", "NSWADT", "NSWDDT", "NSWWCCPD", "NSWIC", "NSWCIMC", "NSWChC", "NSWPC", "VSC", "VSCA",
        "VCC", "VMC", "VCAT", "VChC", "VCrC", "VLRC", "QSC", "QCA", "QDC", "QCAT", "QCATA", "QLC", "QLAC", "QMC",
        "QPEC", "QIRC", "QChC", "ICQ", "WASC", "WASCA", "WADC", "WASAT", "WAIRC", "WACC", "SASC", "SASCFC", "SASCA",
        "SADC", "SACAT", "SAERDC", "SAET", "SAIRC", "SAMC", "SAYC", "SACC", "TASSC", "TASFC", "TASCCA", "TASMC",
        "TASRMPAT", "TASCAT", "ACTSC", "ACTCA", "ACTMC", "ACAT", "NTSC", "NTCA", "NTCCA", "NTLC", "NTCAT", "NTMC",
        "NZSC", "NZCA", "NZHC", "NZDC", "NZEmpC", "UKSC", "UKPC", "UKHL", "EWCA Civ", "EWCA Crim", "EWHC", "CSIH",
        "CSOH", "NICA",
    ]

    /// Report series numbered by volume, whose year goes in round brackets (r 2.2.1). Some have changed, such as VR and
    /// WAR, so only those that never did are here.
    static let volumeSeries: Set<String> = [
        "CLR", "ALR", "ALJR", "FCR", "FLR", "A Crim R", "IR", "IPR", "ACSR", "ACLC", "Fam LR", "LGERA", "MVR", "ALD",
        "AAR", "NTLR", "Tas R", "US", "S Ct", "F 2d", "F 3d", "F 4th", "DLR", "SCR",
    ]

    /// Series by year until they began to number volumes, and the year they did.
    static let volumeSeriesFrom = ["NSWLR": 1982]

    /// CCH series, which number each decision and not its page: "(1992) Aust Torts Reports ¶81-161" (r 2.2.4).
    static let cchSeries: Set<String> = [
        "Aust Torts Reports", "ATPR", "ATPR (Digest)", "FLC", "EOC", "NSW Conv R", "ANZ Conv R", "Q Conv R",
        "Aust Contract Reports", "ANZ Insurance Cases", "AIPC",
    ]

    /// Series by year, which goes in square brackets (r 2.2.1).
    static let yearSeries: Set<String> = [
        "AC", "QB", "KB", "Ch", "Fam", "WLR", "All ER", "Qd R", "Tas SR", "SR (NSW)", "NZLR", "Lloyd's Rep", "BCLC",
        "ICR", "IRLR", "EMLR", "RPC", "FSR", "Cr App R", "P", "CLC", "VLR", "St R Qd", "QSR",
    ]

    static let months = [
        "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November",
        "December",
    ]

    /// Longest first, so that a pattern finds the whole of one (r 1.2).
    static let signals = [
        "See, eg,", "See especially", "See generally", "See also", "But see", "Contra", "Compare", "Cf", "See",
    ]

    /// Parts of an Act or a treaty (ch 3 and 8). The words in full are read too, and a rule asks for the short ones.
    /// Longest first.
    static let legislationParts = [
        "sections", "section", "secs.", "sec.", "secs", "sec", "sub-paras", "sub-para", "sub-divs", "sub-div",
        "sub-cls", "sub-cl", "sub-regs", "sub-reg", "sub-rr", "sub-r", "sub-ss", "sub-s", "ss", "s", "pts", "pt",
        "divs", "div", "subdivs", "subdiv", "schs", "sch", "regs", "reg", "rr", "r", "cls", "cl", "arts", "art",
        "items", "item", "paras", "para", "chs", "ch", "apps", "app", "ords", "ord", "annex", "O", "form",
    ]

    /// Words that a title leaves in lower case unless they come first.
    static let minorWords: Set<String> = [
        "a", "an", "the", "and", "but", "or", "nor", "for", "so", "yet", "as", "at", "by", "in", "of", "off", "on",
        "onto", "per", "to", "up", "via", "with", "from", "into", "over", "than", "upon", "out", "v", "vs", "about",
        "above", "across", "after", "against", "along", "amid", "among", "around", "before", "behind", "below",
        "beneath", "beside", "besides", "between", "beyond", "despite", "down", "during", "except", "inside", "like",
        "near", "outside", "past", "since", "through", "throughout", "till", "toward", "towards", "under",
        "underneath", "unlike", "until", "within", "without", "although", "because", "if", "though", "unless",
        "whereas", "whether", "while", "once", "de", "del", "der", "des", "di", "du", "la", "le", "les", "van",
        "von", "et", "al", "und", "y", "e",
    ]
}
