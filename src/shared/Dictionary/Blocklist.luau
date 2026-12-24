--!strict

----------------------------------------------------------------------
-- Dictionary.Blocklist
----------------------------------------------------------------------
-- Words that do not count as words, for players and bots alike. Brain
-- Fighter is for a young audience and a spelled word is on screen. The
-- Dictionary drops these while loading, so to every caller a blocked word
-- is simply a non-word: same feedback, same cost.
--
-- Whole words only. "sextant" or "cockpit" are not affected by an entry
-- they happen to contain.
--
-- To add an entry: write it lower-case (a-z) in the matching list below,
-- and list its plurals and inflections too; nothing is derived from a
-- stem. It must be in Dictionary/words, which the `dictionary_blocklist`
-- suite checks, so that a typo cannot block nothing unnoticed. A word the
-- corpus does not contain yet belongs in RESERVE.
----------------------------------------------------------------------

-- Present in the word files today.
local CORPUS: { string } = {
	-- sexual
	[[
anally anuses aphrodisiac aphrodisiacs bawd bawdier bawdiest bawdily bawdiness bawds bawdy
bestiality blowjobs boners boobed boobies boobing bordello bordellos breast breasted breasts brothel
brothels buttock buttocks butts clitoral clitorides clitoris clitorises clits coital coitus condom
condoms copulate copulated copulates copulating copulation copulative copulatives crotch crotches
cuckold cunnilingus cybersex dildos dominatrix ejaculate ejaculated ejaculates ejaculating
ejaculation ejaculations ejaculatory erectile erections erogenous erotic erotica erotically
eroticism fannies fanny fetishes fetishism fetishist fetishistic fetishists fondle fondled fondles
fondling foreplay foreskins fornicate fornicated fornicates fornicating fornication fornicator
fornicators genital genitalia genitally genitals gigolo gigolos groin groins grope groped gropes
groping homoerotic hooker hookers hooters hornier horniest horny incest incestuous incestuously
incestuousness intercourse kinkier kinkiest kinkily kinkiness kinky labia labial labials lecher
lecherous lecherously lecherousness lechers lechery lewd lewder lewdest lewdly lewdness libido
libidos lust lusted lustful lustfully lusting lusts masochism masochist masochistic masturbated
masturbates masturbating masturbatory milfs molest molestation molested molester molesters molesting
molests necrophilia necrophiliac necrophiliacs nookie nooky nuder nudes nudest nudism nudist nudists
nudity nympho nymphomania nymphomaniac nymphomaniacs nymphos orgasmic orgasms orgies outercourse
oversexed paedophile paedophiles paedophilia pecker peckers pedophile pedophiles pedophilia penile
penises perversion perversions pervert perverted perverting perverts phalli phallic phallus pimp
pimped pimping pimps porno pornographer pornographers pornographic pornographically pornography
promiscuity promiscuous promiscuously prostitute prostituted prostitutes prostituting prostitution
pubis pussier pussies pussiest raper rapers rapes raping rapist rapists raunchier raunchiest
raunchily raunchiness raunchy rectums sadism sadist sadistic sadomasochism sadomasochist
sadomasochistic sadomasochists scrota scrotal semen sex sexed sexes sexier sexiest sexily sexiness
sexing sexless sexpot sexpots sexting sexual sexuality sexually sexy smut smuts smuttier smuttiest
smuttiness smutty sodomise sodomised sodomises sodomising sodomite sodomites sodomize sodomized
sodomizes sodomizing sodomy spermatozoa spermatozoon spermicidal spermicide spermicides sperms
streetwalker streetwalkers stripper strippers striptease stripteased stripteaser stripteasers
stripteases stripteasing testes testicle testicles testicular testis threesome threesomes titties
undersexed urogenital vaginae vaginal vaginally vaginas vaginitis vibrator vibrators voyeur
voyeurism voyeuristic voyeurs vulvae whorehouse whorehouses whoreish whoring whorish
]],
	-- profanity
	[[
arse arsed arseholes arses arsing asses assholes ballsed ballses ballsier ballsiest ballsing ballsy
bastardisation bastardisations bastardise bastardised bastardises bastardising bastardization
bastardizations bastardize bastardized bastardizes bastardizing bastards bastardy bitched bitchier
bitchiest bitchily bitchiness bitching bitchy bollix bollocking bollockings bollocks bugger buggered
buggering buggers buggery bullshits bullshitted bullshitter bullshitters bullshitting chickenshit
chickenshits cocksucker cocksuckers crapped crapper crappers crappier crappiest crapping crappy
craps cumming cums damnable damnably damnation damned damnedest damning damns dickhead dickheads
douched douches farted farting frig frigged frigging frigs fuckhead fuckheads goddammit goddamn
goddamned hellholes helluva horseshit motherfuckers pisser pissers pisses pissing pissoir pissoirs
pooped pooping poops shitfaced shithead shitheads shitload shitted shittier shittiest shitting
sodding sonsofbitches spanked spanking spankings spanks tosser tossers turd turds twats wanked
wanker wankers wanking wanks
]],
	-- slurs and derogatory terms
	[[
bimbo bimbos chink chinks coolie coolies coons cripple cripples dago dagoes dagos darkie darkies
dykes fagged fagging faggoting fagot fagoting fagots fatso fatsos floozies floozy golliwog golliwogs
gook gooks gyp gypped gypper gyppers gypping gyps harlot harlotry harlots homos honkies honky
hussies hussy kikes kraut krauts midget midgets mongolism mongoloid mongoloids mulatto mulattoes
negroid niggas niggaz poofs poofter poofters psycho psychos redneck rednecks redskin redskins
retarded retards schizo schizos sluts sluttier sluttiest sluttish spastic spastics spics squaw
squaws strumpet strumpets trollop trollops wetbacks whitey wog wogs wop wops yid yids
]],
	-- drugs
	[[
amphetamine amphetamines barbiturate barbiturates bong bongs cannabis cannabises cocaine codeine
crackhead crackheads dope doped doper dopers dopes doping druggie druggies druggy fentanyl ganja
hallucinogen hallucinogenic hallucinogenics hallucinogens hashish heroin heroins junkie junkies
laudanum marijuana mescal mescalin mescaline mescals meth methadone methamphetamine meths morphia
morphine narcotic narcotics narcotisation narcotise narcotised narcotises narcotising narcotization
narcotize narcotized narcotizes narcotizing opiate opiates opioid opioids opium overdose overdosed
overdoses overdosing peyote pothead potheads reefer reefers spliff spliffs stoner stoners toke toked
tokes toking
]],
	-- violence, self-harm and hate
	[[
anorexia anorexic anorexics behead beheaded beheading beheads bloodbath bloodbaths bulimia bulimic
bulimics castrate castrated castrates castrating castration castrations decapitate decapitated
decapitates decapitating decapitation decapitations decapitator decapitators disembowel disemboweled
disemboweling disembowelled disembowelling disembowelment disembowels dismember dismembered
dismembering dismemberment dismembers eviscerate eviscerated eviscerates eviscerating evisceration
fratricidal fratricide fratricides genocidal genocide genocides infanticide infanticides lynch
lynched lyncher lynchers lynches lynching lynchings massacre massacred massacres massacring
matricidal matricide matricides mutilate mutilated mutilates mutilating mutilation mutilations
mutilator mutilators patricidal patricide patricides suicidal suicide suicides supremacist
supremacists torture tortured torturer torturers tortures torturing torturous
]],
}

-- Not in the word files: tools/generate_wordlist.py strips them using
-- tools/wordlists/offensive.txt, which is gitignored. Listed here so that
-- regenerating the words on a machine without that file cannot bring them
-- back.
local RESERVE: { string } = {
	[[
anal anus arsehole ass asshole ballsack bastard bitch bitches blowjob boner boob boobs bullshit butt
butthole clit cock cocks coon crap cum cunt cunts damn dick dicks dildo douche dyke erection fag
faggot faggots fags fart farts fellatio fetish foreskin fuck fucked fucker fuckers fucking fucks
gangbang handjob hardcock hellhole hoe homo hump humping jackoff jizz kike knob lick masturbate
masturbation milf motherfuck motherfucker motherfucking muff negro nigga nigger niggers nipple
nipples nude nutsack orgasm orgy penis piss pissed poop porn pube pubes pubic pussy queef rape raped
rectum retard rimjob scrotum shit shits shitty skank slut slutty spank sperm spic suck tit tits
titty twat urine vagina vulva wank wetback whore whores
]],
}

local function collect(groups: { string }, into: { [string]: boolean })
	for _, group in groups do
		for word in string.gmatch(group, "%a+") do
			into[word] = true
		end
	end
end

local corpus: { [string]: boolean } = {}
local reserve: { [string]: boolean } = {}
collect(CORPUS, corpus)
collect(RESERVE, reserve)

local Blocklist = {}

-- Both sets, keyed by lower-case word. Read-only; exposed for the tests.
Blocklist.corpus = table.freeze(corpus)
Blocklist.reserve = table.freeze(reserve)

-- `word` must already be lower-case.
function Blocklist.contains(word: string): boolean
	return corpus[word] == true or reserve[word] == true
end

return Blocklist
