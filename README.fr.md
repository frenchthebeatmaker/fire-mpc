# Akai Fire pour MPC

🇬🇧 [English](README.md) | 🇫🇷 **Français**

Transformez un **Akai Fire** en surface de contrôle pour une **MPC standalone** sous **MPC OS 3.11** :
transport, pads en couleur, Q-Links, Step Sequencer et lanceur de clips. L'installation se fait avec une carte
SD et un bouton dans le menu de la MPC.

Les noms des menus restent en anglais, comme sur l'écran de la MPC.

## À lire avant d'installer

- **L'installation écrit dans la mémoire interne de votre MPC.** Sauvegardez d'abord vos projets.
- **Vous l'installez à vos propres risques.** Le script est fourni sans garantie, et l'auteur n'est pas
  responsable des dégâts éventuels. Il repose sur des fonctions bêta de la MPC, qu'inMusic ne teste pas et ne
  prend pas en charge pour les scripts tiers.
- **Ne lancez jamais un launcher dont vous ne connaissez pas la provenance.** Un launcher a tous les droits sur
  la machine : il peut effacer vos projets ou empêcher la MPC de démarrer. C'est vrai aussi pour celui-ci. Les
  scripts sont courts : lisez-les, ou faites-les lire par quelqu'un.
- **Ce n'est pas un produit suivi.** Je le partage pour montrer ce qui est possible. Vous pouvez en faire un
  fork, le modifier ou proposer une pull request, mais je ne promets ni réponse, ni correction, ni mise à jour.

Projet indépendant, non affilié à Akai Professional ni à inMusic.

## Machines compatibles

| Machine | État |
|---|---|
| MPC Live III | Testée |
| MPC One+ | Installation testée, fonctions encore à vérifier avec cette version |
| MPC XL | Fonctions principales testées, installation depuis une carte non testée |
| Autres MPC sous 3.11 | Non testées |
| Force | Non prise en charge par l'installation |

## Installer

1. Téléchargez le zip de la dernière version dans **Releases** et décompressez-le.
2. Copiez le dossier `Launchers` à la **racine** d'une carte SD ou d'une clé USB, puis insérez-la dans la MPC.
3. Sur la MPC, allez dans **MENU > Preferences > Enhancements**. Activez **Enable Enhancements** et laissez
   **Launchers** coché.
4. Sauvegardez votre projet et branchez le Fire en USB.
5. Ouvrez **MENU**, allez à la dernière page et appuyez sur **Install Fire**. Rien ne s'affiche : c'est normal.
6. Retournez dans **MENU > Preferences > Enhancements** et activez **Unverified Controller Scripts**. Si
   l'option était déjà activée, désactivez-la, puis réactivez-la.
7. **Fire script installed** s'affiche : vous pouvez jouer. Vous pouvez retirer la carte.

S'il ne se passe rien, ouvrez `install-log.txt` dans `Launchers/Install Fire` sur la carte : il indique si la
copie a fonctionné.

## Ce qui est créé sur votre MPC

**Install Fire** copie deux fichiers sur le **disque interne** de la MPC, dans `MPC Documents/Devices/FTB` :

```text
MPC Documents/                   déjà présent sur votre MPC
└── Devices/                     créé s'il n'existe pas
    └── FTB/                     créé s'il n'existe pas
        ├── ftbFire.ini          indique à la MPC le contrôleur concerné (l'Akai Fire)
        ├── ftbFire.lua          le script : ce que fait chaque bouton, potard et pad
        └── just-installed.txt   temporaire : déclenche le message « Fire script installed »
```

- `Devices` est le dossier où la MPC cherche les scripts de contrôleur. Elle ne regarde que sur le disque
  interne : c'est pour cela qu'il faut y copier les fichiers.
- `just-installed.txt` est supprimé automatiquement au bout de 5 minutes. Si vous éteignez la MPC avant, il
  reste en place et le message peut revenir au démarrage suivant. C'est sans danger, et **Uninstall Fire** le
  supprime aussi.
- Sur la carte, chaque launcher écrit son résultat dans un fichier texte, dans son propre dossier :
  `install-log.txt` ou `uninstall-log.txt`.

Les launchers n'écrivent rien d'autre : ni fichier système, ni projet, ni sample, ni réglage. Ils ne
téléchargent rien et ne redémarrent pas la MPC.

Pour vérifier par vous-même, ouvrez [install.sh](Launchers/Install%20Fire/install.sh) et
[uninstall.sh](Launchers/Uninstall%20Fire/uninstall.sh) : chaque étape y est expliquée simplement, en anglais.

## Désinstaller

1. Ouvrez **MENU**, allez à la dernière page et appuyez sur **Uninstall Fire**.
2. Dans **MENU > Preferences > Enhancements**, désactivez **Unverified Controller Scripts**.

Cela supprime les fichiers indiqués plus haut, puis les dossiers `FTB` et `Devices`, mais seulement s'ils sont
vides. Vos autres scripts restent en place.

## Commandes

| Fire | MPC |
|---|---|
| PLAY, STOP, REC | Lecture, arrêt (deux fois : coupe tous les sons), overdub (ajoute aux notes existantes) |
| SHIFT + PLAY / SHIFT + REC | Lecture depuis le début / Enregistrement (remplace les notes existantes) |
| SELECT (appuyer, puis tourner) | Tempo, banque de pads ou piste. SHIFT : tempo par pas de 0,1 |
| SELECT dans le Browser | Tourner : faire défiler la liste. Appuyer : ouvrir le dossier ou charger l'élément |
| 4 potards | 4 Q-Links. L'écran du Fire affiche le paramètre et sa valeur |
| Bouton gris sous les LED | Page de potards suivante : Q-Links 1 à 4, 5 à 8, 9 à 12, 13 à 16. SHIFT : page précédente |
| SHIFT + potard | Réglage fin |
| ALT + potard | Deux pages plus loin, tant qu'ALT est maintenu |
| GRID ◀ ▶ | Banque de pads |
| BROWSER / PATTERN/SONG | Browser / Song |

| Mode | Ce que font les pads du Fire |
|---|---|
| DRUM | Les 4 banques de pads côte à côte, avec la banque active en couleur |
| STEP | Le Step Sequencer sur la rangée du haut. GRID ◀ ▶ change de mesure |
| NOTE | Pad Perform sur les 16 pads de gauche |
| PERFORM | Lanceur de clips. Maintenir un pad sur une case vide y crée un clip. SHIFT + pad arrête la piste, ALT + pad copie le clip, ALT + case vide le colle, SHIFT + ALT + pad supprime le clip, SHIFT + ALT + STOP arrête tous les clips, MUTE lance la ligne et s'allume tant qu'elle joue, PATTERN et GRID font défiler |

| SHIFT + | Ouvre ou déclenche |
|---|---|
| BROWSER | Menu de la MPC |
| STEP | Grid View |
| NOTE | Timing Correct |
| DRUM | Tap tempo |
| PERFORM | Arrange |
| PATTERN/SONG | Métronome |
| STOP | Décompte |
| GRID ◀ / ▶ | Undo / Redo |

## Changer un raccourci avec Claude, gratuitement

Pas besoin de savoir coder ni d'avoir un abonnement : voir **[CUSTOMIZE.fr.md](CUSTOMIZE.fr.md)**.

## Crédits et licence

- Licence [MIT](LICENSE).
- Format des pads et de l'écran du Fire :
  [akai-fire-handler](https://github.com/jamisonx-dev/akai-fire-handler) (MIT) et la série « Decoding the Akai
  Fire » de [SEGGER](https://blog.segger.com).
- Documentation des scripts de contrôleur et des launchers : le
  [MPC SDK](https://github.com/inmusic-software/mpc-sdk) d'inMusic.

<!-- Translation of README.md, fingerprint 2f549c9965b622ad -->
