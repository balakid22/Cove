# Ayaw magbukas ng Cove?

[English guide](../../TROUBLESHOOTING.md) · [Download ng 2.0.2](https://github.com/balakid22/Cove/releases/tag/v2.0.2) · [Gabay sa mga feature](../../GUIDE.md)

Para sa **Apple silicon Mac na may macOS 14 pataas** ang Cove 2.0. Lokal ang pirma nito at wala pang Apple notarization. Galing sa naunang bersyon ang mga larawan ng macOS sa ibaba. Sa bersyong ito, hanapin ang **Cove** sa Applications at sa mga prompt.

| Ano ang nakikita mo? | Saan magsisimula |
| --- | --- |
| “Cove” Not Opened o hindi ma-verify ng Apple ang app o developer | [Basahin ang warning](#hindi-ma-verify-ng-apple-ang-cove) |
| Damaged, will damage your computer, malware detected, o kusang napunta sa Trash | [Huminto muna](#kapag-may-babala-ng-damage-o-malware) |
| Walang Open Anyway | [Hanapin ang opsyon](#walang-open-anyway) |
| Hindi bumubukas ang installer | [I-check ang Mac at download](#i-check-ang-mac-at-download) |
| Walang window o Dock icon, itim lang ang notch, o may “already running” | [Hanapin ang wave icon](#hanapin-ang-wave-icon) |
| Bukas ang app pero may feature na ayaw gumana | [I-check ang feature](#i-check-ang-feature) |

## Hindi ma-verify ng Apple ang Cove

<img src="Warning.png" width="398" alt="Cove Not Opened. Hindi ma-verify ng Apple kung ligtas ang app. May Move to Trash at Done.">

1. **Basahin ang buong warning.** Sa halimbawang ito, hindi ma-verify ng Apple kung may malware ang Cove. Hindi ito garantiya na ligtas ang file. Kung may nakasulat na **damaged**, **will damage your computer** o may na-detect na malware, [huminto muna](#kapag-may-babala-ng-damage-o-malware).
2. Pindutin ang **Done** para isara ang alert. Kung duda ka sa pinanggalingan ng file, piliin ang **Move to Trash**. Pinakaligtas ang maghintay ng notarized na release.
3. [I-check ang download](#i-check-ang-mac-at-download). Siguraduhing **Applications → Cove** ang binuksan mo. Kung hindi mo makumpirma ang source o ang file, huwag itong patakbuhin.
4. Basahin ang [payo ng Apple tungkol sa security warnings](https://support.apple.com/en-us/102445). Kung personal mong Mac ito, naiintindihan mo ang risk at tiwala ka sa kopyang ito, pumunta sa **Apple menu  → System Settings → Privacy & Security**. Mag-scroll pababa sa **Security**.
5. Hanapin ang linyang may pangalan ng **Cove**. Huwag baguhin ang **Allow applications from**.

   <img src="Security.png" width="498" alt="Ang Open Anyway ay katabi ng mensaheng nagsasabing hinarang ang Cove sa Security section.">

6. Kung pinili mong payagan ang kopyang ito, pindutin ang **Open Anyway** sa tabi ng Cove. May bersyon ng macOS na **Open** muna ang lalabas. I-check ulit ang pangalan, saka kumpirmahin sa **Open** o **Open Anyway**. Kung kailangan, mag-authenticate sa prompt mismo ng macOS. Mag-cancel kapag iba ang app o babala.
7. [Hanapin ang wave icon](#hanapin-ang-wave-icon). Para lang sa kopyang ito sa Mac mo ang pahintulot. Hindi ito Apple notarization.

**Panatilihing naka-on ang Gatekeeper.** Huwag gumamit ng command para alisin ang quarantine o patayin ang security checks. Kung Mac ng trabaho o paaralan ito, kumonsulta sa IT.

### Walang Open Anyway

1. Tingnan kung ang sabi ng macOS ay hindi nito ma-verify ang app o developer. Kung iba ang mensahe, sundin ang gabay para sa mismong babala.
2. Ayon sa [Apple](https://support.apple.com/guide/mac-help/open-an-app-by-overriding-security-settings-mh40617/mac), humigit-kumulang isang oras lang lumalabas ang opsyon pagkatapos subukang buksan ang app. Kung lumipas na ito at tiwala ka sa na-check mong kopya, subukang buksan nang isang beses ang **Applications → Cove**, tapos bumalik sa **Privacy & Security**.
3. Kung wala pa rin, huwag baguhin ang security policy ng Mac. Magtanong sa IT o [i-report ang eksaktong mensahe](#mag-report-ng-problema).

## Kapag may babala ng damage o malware

**Huwag pindutin ang Open Anyway sa mga kasong ito.** Magkaiba ang [mga babalang ito at ang hindi ma-verify na developer](https://support.apple.com/en-us/102445).

- **Will damage your computer, malware detected, o kusang inilipat sa Trash** — Sundin ang payo ng macOS sa pagtanggal. Huwag ibalik o buksan ang kopyang iyon.
- **Damaged o kulang ang na-download na file** — Itapon ang sirang kopya. Kung walang malware alert, puwedeng kumuha ng bagong DMG sa opisyal na release at i-check ito bago buksan. Kapag naulit ang warning, huminto at i-report ito.
- **Hindi tugma ang checksum o pumalya ang update verification** — Huwag i-install ang file. Panatilihin ang kasalukuyang app at i-report ang error.

## I-check ang Mac at download

1. Sa **Apple menu  → About This Mac**, tingnan ang chip at macOS version. Kailangan ang Apple silicon at macOS 14 pataas. Hindi puwede sa Intel Mac ang `arm64` installer.
2. Sa [opisyal na release ng 2.0.2](https://github.com/balakid22/Cove/releases/tag/v2.0.2), buksan ang **Assets** at piliin ang **Cove.dmg**. Pang-check ng file ang `.sig` at `.sha256`. Para sa developers ang source code.
3. Kung nasa Downloads ang DMG, buksan ang **Terminal** at gamitin ang command na ito para i-check ang file. Wala itong babaguhin sa Mac.

   ```sh
   shasum -a 256 ~/Downloads/Cove.dmg
   ```

   Para sa **2.0.2 lang**, dapat eksaktong ganito ang unang 64 na character ng resulta.

   ```text
   c1abf325b800e1ec587a3d4bd476120b308d009e8cb4b3e6dd39133253bd19ca
   ```

   Kapag tugma, kapareho ng release ang file. Hindi nito napapatunayan ang pagkakakilanlan ng developer o kung ligtas ang app. Kung walang makitang file ang Terminal, i-check ang pangalan at folder. Sariling checksum ng release ang gamitin para sa ibang bersyon.
4. Kung may bukas nang Cove, [i-save muna ang temporary files at isara ang app](#hanapin-ang-wave-icon) bago palitan. [I-back up ang lumang Swift na Cove](../../GUIDE.md#switching-versions) sa labas ng Applications. Buksan ang DMG at i-drag ang **Cove** papunta sa **Applications**.

   <img src="Install.png" width="694" alt="I-drag ang Cove na may tatlong alon papunta sa asul na folder na Applications.">

5. Hintaying matapos ang pagkopya. I-eject ang Cove disk image sa Finder at buksan ang **Finder → Applications → Cove**. Kung may warning, basahin muna ang eksaktong mensahe.

## Hanapin ang wave icon

1. Hanapin ang wave na may **Cove** sa menu bar at piliin ang **Settings…**. Walang Dock icon ang Cove.
2. Kung mababa ang panel, pumunta sa **Appearance** at i-off ang **Move panel down 84 pt**. Normal na itim lang ito kapag naka-pause o walang tumutugtog. Lumabas muna sa full screen at tingnan ang trigger sa [Behavior](../../GUIDE.md#behavior).
3. Kung dalawa ang panel, maaaring bukas din ang 0.12.4. I-save sa Finder ang temporary attachments at itabi ang kailangan mo sa clipboard history bago isara ang lumang app. I-on ang [Launch at Login](../../GUIDE.md#launch-at-login) sa isa lang.
4. Kung wala sa menu bar, hanapin ang **Cove** sa Activity Monitor. Kung hindi tumatakbo, buksan ang **Applications → Cove**. Kung paulit-ulit na nagsasara, [i-report ang problema](#mag-report-ng-problema).

<img src="../v2/Settings1.png" width="560" alt="Naka-off ang Move panel down 84 pt sa Appearance ng Cove 2.0.">

## I-check ang feature

Pahintulutan lang ang mga feature na gagamitin mo. Hindi kailangan ng Accessibility o Full Disk Access para sa basic panel.

| Problema | Subukan ito |
| --- | --- |
| Retry sa Music o Spotify | Mag-play sa desktop app. Piliin ang **Settings → Mini Player → Retry** at i-check ang [Automation](../../GUIDE.md#connect-and-play). |
| Walang waveform | Sa macOS 14.2 pataas, i-on ang **Show waveform while playing**. Tingnan ang [audio permission at mga limitasyon](../../GUIDE.md#live-waveform). |
| Walang Calendar o Reminders | Sa **Settings → Productivity**, piliin ang **Connect** sa tabi ng gustong serbisyo at basahin ang [permission prompt](../../GUIDE.md#calendar-and-productivity). |
| Walang clipboard history | Piliin ang **Clipboard → Start for this session**, tapos mag-copy ng bagong item. [Privacy ng clipboard](../../GUIDE.md#clipboard-history) |
| Ayaw mag-launch sa login o mag-update | Tingnan ang [Launch at Login](../../GUIDE.md#launch-at-login) o [Updates](../../GUIDE.md#check-for-updates). Panatilihin ang Cove sa Applications. |

### Ayaw magbukas sa login pagkatapos ng update

1. Buksan ang **System Settings → General → Login Items & Extensions → Open at Login**.
2. Kung may **Cove 2.0 Preview** pa sa listahan, piliin lang ang lumang entry at pindutin ang **−**. Itabi ang backup ng app.
3. Kung wala pang **Cove** sa listahan, pindutin ang **+** at piliin ang **Applications → Cove.app**. Dapat isang Cove lang ang naka-on. Huwag galawin ang ibang app.
4. I-save ang mga kailangan mo sa Shelf at clipboard. Isara ang Cove, buksan ulit mula sa Applications at i-check ang **Settings → Behavior → Launch at Login**.

## Mag-report ng problema

[Magbukas ng GitHub issue](https://github.com/balakid22/Cove/issues/new). Isama ang Mac chip, macOS at Cove versions, pinanggalingan ng download, hakbang kung saan nagkaproblema at eksaktong alert. Pampubliko ang issues. Alisin muna sa screenshot ang pangalan, account details, file paths at personal na impormasyon. Huwag magbahagi ng password o verification code.
