# Changer un raccourci avec Claude, gratuitement

🇬🇧 [English](CUSTOMIZE.md) | 🇫🇷 **Français**

Tout se fait dans une conversation normale sur [claude.ai](https://claude.ai) ou dans l'application Claude. Vous
remplacez quelques lignes dans un fichier, puis vous réinstallez depuis la carte SD.

## 1. Demander la modification

Ouvrez une nouvelle conversation et joignez ces deux fichiers :

- `CLAUDE.md`, les instructions pour Claude ;
- `Launchers/Install Fire/ftbFire.lua`, le script.

Copiez ensuite ce message et changez la première ligne.

> Je veux que SHIFT + NOTE ouvre Track Mute au lieu de Timing Correct.
>
> Suis les instructions de CLAUDE.md. Ne renvoie pas tout le fichier : donne-moi seulement le bloc exact à
> trouver dans ftbFire.lua et le bloc qui le remplace. Explique en une phrase ce qui change.

## 2. Faire la modification

1. Gardez une copie de `ftbFire.lua`, pour pouvoir revenir en arrière.
2. Ouvrez `ftbFire.lua` dans un éditeur de texte simple : Bloc-notes sur Windows, TextEdit sur Mac. Pas Word.
3. Cherchez le bloc donné par Claude (Ctrl + F ou Cmd + F), remplacez-le et enregistrez. Le fichier doit
   toujours s'appeler `ftbFire.lua`, sans `.txt` à la fin.

## 3. Réinstaller

1. Remplacez `ftbFire.lua` dans `Launchers/Install Fire` sur votre carte SD.
2. Sur la MPC, appuyez sur **Install Fire**, puis désactivez et réactivez **Unverified Controller Scripts**.

## Si ça ne marche plus

- Remettez votre copie de `ftbFire.lua` et réinstallez.
- Ou expliquez à Claude ce qui se passe, dans la même conversation.
- Pour tout arrêter : appuyez sur **Uninstall Fire**, puis désactivez **Unverified Controller Scripts**.
  Débrancher le Fire arrête aussi le script.

Claude peut se tromper. Changez **une seule chose à la fois**, et essayez-la avant de passer à la suivante.

<!-- Translation of CUSTOMIZE.md, fingerprint 99acfaaeee710b47 -->
