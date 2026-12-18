# Clé de signature des APK d'essai

`debug.keystore` est une clé de **debug** (mot de passe public « android »), toujours la même :
chaque nouvel APK d'essai s'installe donc par-dessus l'ancien, sans désinstaller.

Elle ne sert qu'aux essais. Pour publier sur Google Play, il faudra une vraie clé de publication,
gardée secrète (jamais dans le dépôt).
