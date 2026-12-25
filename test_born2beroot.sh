#!/usr/bin/env bash
# **************************************************************************** #
#  test_born2beroot.sh - mock Born2beRoot defense (English / French)           #
#                                                                              #
#  Usage (from anywhere, no VM needed for the quiz):                           #
#      bash test_born2beroot.sh                -> asks language, OS, bonus     #
#      bash test_born2beroot.sh fr debian      -> skips these menus            #
#      bash test_born2beroot.sh en rocky bonus -> with the bonus questions     #
#      bash test_born2beroot.sh fr debian all  -> every question (long)        #
#                                                                              #
#  - Concepts: multiple choice, one random question per topic.                 #
#  - Demonstrations: a few random tasks to do in your VM. You see the          #
#    expected answer, then you grade yourself.                                 #
#  - The script never runs any command on your machine or your VM.             #
#  - Do NOT put this file in your repository.                                  #
# **************************************************************************** #

N_DEMO=5	# number of demonstrations in a normal run

if [ -t 1 ]; then
	R=$'\e[31m'; G=$'\e[32m'; Y=$'\e[33m'; B=$'\e[1;34m'; CY=$'\e[1;36m'; BD=$'\e[1m'
	D=$'\e[2m'; N=$'\e[0m'
else
	R=''; G=''; Y=''; B=''; CY=''; BD=''; D=''; N=''
fi

# --------------------------------- Arguments -------------------------------- #
UI='' OS='' BONUS='' ALL=0
for a in "$@"; do
	case "$a" in
		fr|en)        UI=$a ;;
		debian|rocky) OS=$a ;;
		bonus)        BONUS=1 ;;
		all)          ALL=1 ;;
		*)
			echo "Usage: bash $0 [en|fr] [debian|rocky] [bonus] [all]" >&2
			exit 2 ;;
	esac
done
# An OS on the command line means "no menu": the bonus must then be asked for.
[ -n "$OS" ] && [ -z "$BONUS" ] && BONUS=0

# ----------------------------------- Tools ---------------------------------- #
# t <english> <french>: sets T to the text in the chosen language ("=": same)
t() {
	T=$1
	[ "$UI" = fr ] && [ "$2" != "=" ] && T=$2
	return 0
}

# say <english> <french>
say() { t "$1" "$2"; printf '%s\n' "$T"; }

# ask <prompt>: reads one line in REPLY; the end of input stops the defense
ask() {
	printf '%s' "$1"
	if ! IFS= read -r REPLY; then
		printf '\n'
		finish 1
	fi
	REPLY=${REPLY//[[:space:]]/}
	case "$REPLY" in q|Q) finish 1 ;; esac
}

# wrap <first prefix> <next prefix> <text>: wraps each line of text at 78 columns
wrap() {
	local pre=$1 next=$2 raw line w words
	while IFS= read -r raw; do
		line=''
		next=$2
		[ "${raw:0:2}" = '- ' ] && next="$2  "
		IFS=' ' read -r -a words <<< "$raw"
		for w in "${words[@]}"; do
			if [ -n "$line" ] && [ $(( ${#next} + ${#line} + 1 + ${#w} )) -gt 78 ]; then
				printf '%s%s\n' "$pre" "$line"
				pre=$next
				line=$w
			else
				line=${line:+$line }$w
			fi
		done
		printf '%s%s\n' "$pre" "$line"
		pre=$2
	done <<< "$3"
}

# shuffle <items...>: sets SHUF to the items in a random order
shuffle() {
	local i j tmp
	SHUF=("$@")
	for (( i = $# - 1; i > 0; i-- )); do
		j=$(( RANDOM % (i + 1) ))
		tmp=${SHUF[i]}; SHUF[i]=${SHUF[j]}; SHUF[j]=$tmp
	done
}

banner() {
	local i logo=(
		'        :::      ::::::::'
		'      :+:      :+:    :+:'
		'    +:+ +:+         +:+'
		'  +#+  +:+       +#+'
		'+#+#+#+#+#+   +#+'
		'     #+#    #+#'
		'    ###   ########.fr'
	)
	local text=('' '' "${BD}Born2beRoot mock defense$N" "${D}unofficial, single file$N" '' '' '')

	printf '\n'
	for i in "${!logo[@]}"; do
		printf '  %s%-25s%s    %s\n' "$CY" "${logo[$i]}" "$N" "${text[$i]}"
	done
	printf '\n'
}

topic_name() {
	case "$1" in
		vm)       t "Virtual machine" "Machine virtuelle" ;;
		os)       t "Operating system" "Système d'exploitation" ;;
		mac)      [ "$OS" = rocky ] && T="SELinux" || T="AppArmor" ;;
		password) t "Password policy" "Politique de mot de passe" ;;
		user)     t "Users, groups, hostname" "Utilisateurs, groupes, hostname" ;;
		lvm)      t "Partitions and LVM" "Partitions et LVM" ;;
		sudo)     T="sudo" ;;
		firewall) [ "$OS" = rocky ] && T="firewalld" || T="UFW" ;;
		ssh)      T="SSH" ;;
		cron)     t "monitoring.sh and cron" "monitoring.sh et cron" ;;
		bonus)    T="Bonus" ;;
	esac
}

N_GOOD=0 N_BAD=0 N_DOK=0 N_DKO=0 REVISE=' '

# revise <topic>: remembers a topic to revise, once
revise() {
	case "$REVISE" in *" $1 "*) ;; *) REVISE="$REVISE$1 " ;; esac
}

# finish <1 if stopped early>
finish() {
	local x total=$(( N_GOOD + N_BAD + N_DOK + N_DKO ))
	[ "$total" -eq 0 ] && exit 1
	printf '\n%s== ' "$B"; t "Result" "Résultat"; printf '%s ==%s\n' "$T" "$N"
	[ "$1" = 1 ] && { t "Stopped before the end." "Arrêté avant la fin."; printf '  %s%s%s\n' "$Y" "$T" "$N"; }
	t "Concepts" "Concepts"
	printf '  %s: %s%d%s / %d\n' "$T" "$BD" "$N_GOOD" "$N" $(( N_GOOD + N_BAD ))
	t "Demonstrations (self-graded)" "Démonstrations (auto-évaluées)"
	printf '  %s: %s%d%s / %d\n' "$T" "$BD" "$N_DOK" "$N" $(( N_DOK + N_DKO ))
	if [ "$REVISE" != ' ' ]; then
		t "To revise:" "À réviser :"
		printf '\n  %s%s%s\n' "$Y" "$T" "$N"
		for x in $REVISE; do
			topic_name "$x"
			printf '    - %s\n' "$T"
		done
		printf '\n'
		t "In a real defense, the evaluation stops at the first part that fails or is not clearly explained." \
			"En vraie soutenance, l'évaluation s'arrête à la première partie ratée ou mal expliquée."
		wrap '  ' '  ' "$T"
	fi
	printf '\n%s%s%s\n' "$D" '────────────────────────────────────────────────────────────────────────────' "$N"
	t "Disclaimer: this is only a helper. The questions come from the subject (5.2) and from public copies of the evaluation sheet: the real one may differ, and your evaluator can ask anything else. Be ready to explain everything in your own words." \
		"Attention : ce script n'est qu'une aide. Les questions viennent du sujet (5.2) et de copies publiques du barème : le vrai peut être différent, et ton correcteur peut poser d'autres questions. Sois prêt à tout expliquer avec tes propres mots."
	wrap '' '' "$T"
	[ "$1" = 0 ] && [ $(( N_BAD + N_DKO )) -eq 0 ]
	exit
}

# ----------------------------------- Menus ---------------------------------- #
banner
while [ -z "$UI" ]; do
	ask "Language / Langue:  1) English  2) Français  > "
	case "$REPLY" in 1|en|EN) UI=en ;; 2|fr|FR) UI=fr ;; esac
done
while [ -z "$OS" ]; do
	t "Your VM runs:" "Ta VM tourne sous :"
	ask "$T  1) Debian  2) Rocky  > "
	case "$REPLY" in 1) OS=debian ;; 2) OS=rocky ;; esac
done
while [ -z "$BONUS" ]; do
	t "Did you do the bonus? (y/n) > " "As-tu fait les bonus ? (o/n) > "
	ask "$T"
	case "$REPLY" in y|Y|o|O) BONUS=1 ;; n|N) BONUS=0 ;; esac
done

# ------------------------------- Question bank ------------------------------ #
# Each text is given in English, then in French ("=" when it is the same).
# mcq <topic> <any|debian|rocky> <question> <right answer> <wrong> <wrong> <wrong> <why>
Q_TOPIC=() Q_TEXT=() Q_GOOD=() Q_BAD1=() Q_BAD2=() Q_BAD3=() Q_WHY=()
mcq() {
	local n=${#Q_TOPIC[@]}
	[ $# -eq 14 ] || { echo "Internal error: bad question: $3" >&2; exit 2; }
	[ "$2" = any ] || [ "$2" = "$OS" ] || return 0
	[ "$1" = bonus ] && [ "$BONUS" = 0 ] && return 0
	Q_TOPIC[n]=$1
	t "$3" "$4";    Q_TEXT[n]=$T
	t "$5" "$6";    Q_GOOD[n]=$T
	t "$7" "$8";    Q_BAD1[n]=$T
	t "$9" "${10}";    Q_BAD2[n]=$T
	t "${11}" "${12}"; Q_BAD3[n]=$T
	t "${13}" "${14}"; Q_WHY[n]=$T
}

# demo <topic> <any|debian|rocky> <task> <expected>
D_TOPIC=() D_TEXT=() D_WANT=()
demo() {
	local n=${#D_TOPIC[@]}
	[ $# -eq 6 ] || { echo "Internal error: bad task: $3" >&2; exit 2; }
	[ "$2" = any ] || [ "$2" = "$OS" ] || return 0
	[ "$1" = bonus ] && [ "$BONUS" = 0 ] && return 0
	D_TOPIC[n]=$1
	t "$3" "$4"; D_TEXT[n]=$T
	t "$5" "$6"; D_WANT[n]=$T
}

# --- Virtual machine
mcq vm any \
	"How does a virtual machine work?" \
	"Comment fonctionne une machine virtuelle ?" \
	"A hypervisor shares the host's hardware between isolated guest systems" \
	"Un hyperviseur partage le matériel de l'hôte entre des systèmes invités isolés" \
	"The guest system replaces the host system until the next reboot" \
	"Le système invité remplace le système hôte jusqu'au prochain redémarrage" \
	"The guest is a group of processes that uses the kernel of the host" \
	"L'invité est un groupe de processus qui utilise le noyau de l'hôte" \
	"The guest system runs on a remote server and is only displayed locally" \
	"Le système invité tourne sur un serveur distant et est seulement affiché ici" \
	"The hypervisor (VirtualBox, UTM) gives each VM virtual CPU, RAM, disk and network. Each VM boots its own kernel; sharing the host's kernel is what containers (Docker) do." \
	"L'hyperviseur (VirtualBox, UTM) donne à chaque VM un CPU, de la RAM, un disque et un réseau virtuels. Chaque VM démarre son propre noyau ; partager le noyau de l'hôte, c'est ce que font les conteneurs (Docker)."
mcq vm any \
	"What is a good reason to use virtual machines?" \
	"Quelle est une bonne raison d'utiliser des machines virtuelles ?" \
	"Testing or isolating systems on one machine, without risk for the host" \
	"Tester ou isoler des systèmes sur une seule machine, sans risque pour l'hôte" \
	"Getting better performance than an installation directly on the hardware" \
	"Obtenir de meilleures performances qu'une installation directe sur le matériel" \
	"Having more RAM and CPU cores than the host physically has" \
	"Avoir plus de RAM et de coeurs CPU que ce que l'hôte possède physiquement" \
	"Not having to update or secure the guest operating system any more" \
	"Ne plus avoir à mettre à jour ni à sécuriser le système invité" \
	"Isolation, several systems on one machine, snapshots, easy copies. The price is a small loss of performance, and a VM must be secured like any server." \
	"Isolation, plusieurs systèmes sur une machine, snapshots, copies faciles. En échange, on perd un peu de performances, et une VM se sécurise comme n'importe quel serveur."
mcq vm any \
	"Why does the signature of your virtual disk change after you start the VM?" \
	"Pourquoi la signature de ton disque virtuel change-t-elle après un démarrage de la VM ?" \
	"The system writes to its disk, and any changed byte changes the SHA-1" \
	"Le système écrit sur son disque, et le moindre octet modifié change le SHA-1" \
	"VirtualBox generates a new random signature at each start of the VM" \
	"VirtualBox génère une nouvelle signature aléatoire à chaque démarrage" \
	"The SHA-1 is computed from the date of the last start of the VM" \
	"Le SHA-1 est calculé à partir de la date du dernier démarrage de la VM" \
	"The disk is encrypted again with a new key each time it is unlocked" \
	"Le disque est rechiffré avec une nouvelle clé à chaque déverrouillage" \
	"Logs, timestamps... are written at each boot. Work on a copy of the disk, or on a snapshot made for the defense and deleted afterwards: if signature.txt does not match, the grade is 0." \
	"Des logs, des dates... sont écrits à chaque démarrage. Travaille sur une copie du disque, ou sur un snapshot créé pour la soutenance puis supprimé : si signature.txt ne correspond pas, la note est 0."

# --- Operating system
mcq os any \
	"What is a basic difference between Debian and Rocky Linux?" \
	"Quelle est une différence de base entre Debian et Rocky Linux ?" \
	"Debian uses .deb packages and APT, Rocky uses .rpm packages and DNF" \
	"Debian utilise des paquets .deb et APT, Rocky des paquets .rpm et DNF" \
	"Debian uses the Linux kernel, Rocky uses a kernel written by Red Hat" \
	"Debian utilise le noyau Linux, Rocky un noyau écrit par Red Hat" \
	"Debian is made for desktops only, Rocky is made for servers only" \
	"Debian est réservé aux postes de travail, Rocky est réservé aux serveurs" \
	"Debian is free software, Rocky needs a paid Red Hat subscription" \
	"Debian est un logiciel libre, Rocky demande un abonnement Red Hat payant" \
	"Debian is an independent community distribution. Rocky is a free rebuild compatible with Red Hat Enterprise Linux, common in companies. Both are used on servers." \
	"Debian est une distribution communautaire indépendante. Rocky est une reconstruction gratuite, compatible avec Red Hat Enterprise Linux, courante en entreprise. Les deux servent sur des serveurs."
mcq os debian \
	"What is the difference between apt and aptitude?" \
	"Quelle est la différence entre apt et aptitude ?" \
	"aptitude also has a text interface and offers several ways to fix conflicts" \
	"aptitude a aussi une interface texte et propose plusieurs solutions aux conflits" \
	"apt installs .deb packages, while aptitude installs .rpm packages" \
	"apt installe des paquets .deb, alors qu'aptitude installe des paquets .rpm" \
	"apt downloads from the official repositories, aptitude from any website" \
	"apt télécharge depuis les dépôts officiels, aptitude depuis n'importe quel site" \
	"aptitude is the old name of apt: they are now the same program" \
	"aptitude est l'ancien nom d'apt : c'est maintenant le même programme" \
	"Both manage the same .deb packages through APT. apt is a simple command line tool. aptitude is higher level: interactive interface, finer dependency resolution, 'aptitude why', and it removes unused dependencies by itself." \
	"Les deux gèrent les mêmes paquets .deb avec APT. apt est un outil en ligne de commande simple. aptitude est de plus haut niveau : interface interactive, résolution des dépendances plus fine, 'aptitude why', et il supprime seul les dépendances inutilisées."
mcq os rocky \
	"What is DNF?" \
	"Qu'est-ce que DNF ?" \
	"The package manager that replaced YUM and resolves .rpm dependencies" \
	"Le gestionnaire de paquets qui a remplacé YUM et résout les dépendances .rpm" \
	"The firewall service that filters the network traffic on Red Hat systems" \
	"Le service de pare-feu qui filtre le trafic réseau sur les systèmes Red Hat" \
	"The tool that converts .deb packages into packages Rocky can install" \
	"L'outil qui convertit les paquets .deb en paquets installables sur Rocky" \
	"The security module that limits what each installed package can access" \
	"Le module de sécurité qui limite les accès de chaque paquet installé" \
	"dnf finds packages in the repositories, resolves dependencies and installs them; rpm is the low-level tool that handles a single package file." \
	"dnf cherche les paquets dans les dépôts, résout les dépendances et les installe ; rpm est l'outil bas niveau qui gère un seul fichier de paquet."
mcq os any \
	"Why must the VM have no graphical interface?" \
	"Pourquoi la VM ne doit-elle pas avoir d'interface graphique ?" \
	"A server needs only minimal services: fewer resources, fewer flaws" \
	"Un serveur n'a besoin que du minimum : moins de ressources, moins de failles" \
	"X.org and Wayland cannot run on an encrypted LVM partition" \
	"X.org et Wayland ne peuvent pas tourner sur une partition LVM chiffrée" \
	"A graphical interface would prevent SSH from listening on port 4242" \
	"Une interface graphique empêcherait SSH d'écouter sur le port 4242" \
	"VirtualBox is not able to display the graphical interface of a guest" \
	"VirtualBox ne sait pas afficher l'interface graphique d'un invité" \
	"Every installed service uses resources and can have vulnerabilities. A server is administered remotely, with SSH. In this project, a graphical server means a grade of 0." \
	"Chaque service installé consomme des ressources et peut avoir des failles. Un serveur s'administre à distance, en SSH. Dans ce projet, un serveur graphique donne la note de 0."

# --- AppArmor / SELinux
mcq mac debian \
	"What is AppArmor?" \
	"Qu'est-ce qu'AppArmor ?" \
	"A kernel security module that limits each program with a profile" \
	"Un module de sécurité du noyau qui limite chaque programme avec un profil" \
	"An antivirus that scans the files of the system at each startup" \
	"Un antivirus qui analyse les fichiers du système à chaque démarrage" \
	"A firewall that filters connections according to the application" \
	"Un pare-feu qui filtre les connexions selon l'application" \
	"A tool that encrypts the data of the installed applications" \
	"Un outil qui chiffre les données des applications installées" \
	"It is Mandatory Access Control (MAC): even a program run by root can only access what its profile allows. Check it with: sudo aa-status" \
	"C'est du contrôle d'accès obligatoire (MAC) : même lancé par root, un programme n'accède qu'à ce que son profil autorise. Pour vérifier : sudo aa-status"
mcq mac rocky \
	"What is SELinux?" \
	"Qu'est-ce que SELinux ?" \
	"A kernel security module that applies access rules based on labels" \
	"Un module de sécurité du noyau qui applique des règles d'accès par étiquettes" \
	"A hardened version of the Linux kernel installed next to the normal one" \
	"Une version renforcée du noyau Linux installée à côté du noyau normal" \
	"A firewall that filters connections according to the application" \
	"Un pare-feu qui filtre les connexions selon l'application" \
	"An antivirus that scans the files of the system at each startup" \
	"Un antivirus qui analyse les fichiers du système à chaque démarrage" \
	"It is Mandatory Access Control (MAC): processes, files and ports have a context, and the policy says who can access what, even for root. Check it with: sestatus" \
	"C'est du contrôle d'accès obligatoire (MAC) : processus, fichiers et ports ont un contexte, et la politique dit qui accède à quoi, même pour root. Pour vérifier : sestatus"
mcq mac any \
	"What is the main difference between AppArmor and SELinux?" \
	"Quelle est la différence principale entre AppArmor et SELinux ?" \
	"AppArmor rules use file paths, SELinux rules use labels" \
	"Les règles d'AppArmor utilisent les chemins, celles de SELinux des étiquettes" \
	"AppArmor protects the network, SELinux protects the files" \
	"AppArmor protège le réseau, SELinux protège les fichiers" \
	"AppArmor applies to normal users, SELinux applies only to root" \
	"AppArmor s'applique aux utilisateurs normaux, SELinux seulement à root" \
	"AppArmor works in user space, SELinux works in the kernel" \
	"AppArmor fonctionne en espace utilisateur, SELinux dans le noyau" \
	"Both are kernel modules for mandatory access control. AppArmor (profiles per program, based on paths) is simpler; SELinux (labels on everything) is finer but more complex." \
	"Les deux sont des modules du noyau de contrôle d'accès obligatoire. AppArmor (un profil par programme, basé sur les chemins) est plus simple ; SELinux (des étiquettes partout) est plus fin mais plus complexe."
mcq mac rocky \
	"sshd refuses to start on port 4242 with SELinux enforcing. What is the right fix?" \
	"sshd refuse de démarrer sur le port 4242 avec SELinux en mode enforcing. Quelle est la bonne solution ?" \
	"Add port 4242 to the ssh_port_t type with semanage" \
	"Ajouter le port 4242 au type ssh_port_t avec semanage" \
	"Set SELinux to disabled in /etc/selinux/config" \
	"Passer SELinux à disabled dans /etc/selinux/config" \
	"Run sshd from the root account instead of systemd" \
	"Lancer sshd depuis le compte root au lieu de systemd" \
	"Open port 4242 in firewalld before starting sshd" \
	"Ouvrir le port 4242 dans firewalld avant de lancer sshd" \
	"semanage port -a -t ssh_port_t -p tcp 4242. The subject wants SELinux running and adapted to the project, not disabled. The firewall is a separate layer." \
	"semanage port -a -t ssh_port_t -p tcp 4242. Le sujet veut que SELinux tourne et soit adapté au projet, pas désactivé. Le pare-feu est une couche séparée."

# --- Password policy
mcq password any \
	"What is a real drawback of a strict password policy?" \
	"Quel est un vrai inconvénient d'une politique de mot de passe stricte ?" \
	"Users may write passwords down or only change one character" \
	"Les utilisateurs peuvent les noter ou ne changer qu'un caractère" \
	"Long passwords make each SSH connection noticeably slower" \
	"Les mots de passe longs ralentissent nettement chaque connexion SSH" \
	"Complex passwords can no longer be hashed in /etc/shadow" \
	"Les mots de passe complexes ne peuvent plus être hachés dans /etc/shadow" \
	"The administrator has to know the password of every user" \
	"L'administrateur doit connaître le mot de passe de chaque utilisateur" \
	"Advantage: brute force and leaked passwords are less effective. Drawback: it is harder to live with, so people work around it. 'Because the subject asks for it' is not an accepted answer in the defense." \
	"Avantage : la force brute et les mots de passe volés sont moins efficaces. Inconvénient : c'est plus contraignant, donc les gens contournent. 'Parce que le sujet le demande' n'est pas une réponse acceptée en soutenance."
mcq password any \
	"You set PASS_MAX_DAYS to 30 in /etc/login.defs. Who does it apply to?" \
	"Tu mets PASS_MAX_DAYS à 30 dans /etc/login.defs. À qui cela s'applique-t-il ?" \
	"Only to accounts created afterwards: use chage for the others" \
	"Seulement aux comptes créés ensuite : il faut chage pour les autres" \
	"To all accounts immediately, including the root account" \
	"À tous les comptes immédiatement, y compris le compte root" \
	"To all accounts, but only after the next reboot of the server" \
	"À tous les comptes, mais seulement après le prochain redémarrage" \
	"Only to the members of the sudo group, at their next login" \
	"Seulement aux membres du groupe sudo, à leur prochaine connexion" \
	"The values are copied to /etc/shadow when an account is created. For root and your user: chage -M 30 -m 2 -W 7 <user>, then check with chage -l <user>." \
	"Les valeurs sont copiées dans /etc/shadow à la création du compte. Pour root et ton utilisateur : chage -M 30 -m 2 -W 7 <user>, puis vérifie avec chage -l <user>."
mcq password any \
	"Which tool checks the length, uppercase letters and repeated characters of a new password?" \
	"Quel outil vérifie la longueur, les majuscules et les répétitions d'un nouveau mot de passe ?" \
	"The PAM module pam_pwquality" \
	"Le module PAM pam_pwquality" \
	"The chage command" \
	"La commande chage" \
	"The /etc/sudoers file" \
	"Le fichier /etc/sudoers" \
	"The /etc/shadow file" \
	"Le fichier /etc/shadow" \
	"minlen, ucredit, lcredit, dcredit, maxrepeat, usercheck, difok, enforce_for_root. chage and login.defs only handle the expiry." \
	"minlen, ucredit, lcredit, dcredit, maxrepeat, usercheck, difok, enforce_for_root. chage et login.defs ne gèrent que l'expiration."
mcq password any \
	"In the pwquality options, what does ucredit=-1 mean?" \
	"Dans les options de pwquality, que veut dire ucredit=-1 ?" \
	"At least one uppercase letter is required" \
	"Au moins une majuscule est obligatoire" \
	"At most one uppercase letter is allowed" \
	"Au plus une majuscule est autorisée" \
	"The uppercase letter check is disabled" \
	"La vérification des majuscules est désactivée" \
	"The user has only one try to enter it" \
	"L'utilisateur n'a droit qu'à un seul essai" \
	"A negative value is a required minimum. A positive value is a bonus that counts towards the length. Same for lcredit (lowercase) and dcredit (digits)." \
	"Une valeur négative est un minimum obligatoire. Une valeur positive est un bonus compté dans la longueur. Pareil pour lcredit (minuscules) et dcredit (chiffres)."

# --- Users, groups, hostname
mcq user any \
	"What happens with 'usermod -G evaluating bob' (without -a)?" \
	"Que se passe-t-il avec 'usermod -G evaluating bob' (sans -a) ?" \
	"bob is removed from his other secondary groups" \
	"bob est retiré de ses autres groupes secondaires" \
	"bob is added to the group, exactly as with -a" \
	"bob est ajouté au groupe, exactement comme avec -a" \
	"The command fails because -a is mandatory" \
	"La commande échoue car -a est obligatoire" \
	"The group is created, but bob is not added to it" \
	"Le groupe est créé, mais bob n'y est pas ajouté" \
	"-G replaces the whole list, -aG appends to it. Forgetting -a can remove a user from the sudo group. The change is active at the next login." \
	"-G remplace toute la liste, -aG ajoute à la liste. Oublier -a peut retirer un utilisateur du groupe sudo. Le changement est actif à la prochaine connexion."
mcq user any \
	"Why update /etc/hosts when you change the hostname?" \
	"Pourquoi modifier /etc/hosts quand on change le hostname ?" \
	"So that the machine can still resolve its own name to an address" \
	"Pour que la machine puisse encore traduire son propre nom en adresse" \
	"Because the hostname is only stored in this file" \
	"Parce que le hostname est uniquement stocké dans ce fichier" \
	"To announce the new name to the other machines of the network" \
	"Pour annoncer le nouveau nom aux autres machines du réseau" \
	"To allow SSH connections that come from the new hostname" \
	"Pour autoriser les connexions SSH venant du nouveau hostname" \
	"The name itself is in /etc/hostname (hostnamectl set-hostname). If /etc/hosts still has the old one, sudo can print 'unable to resolve host'." \
	"Le nom lui-même est dans /etc/hostname (hostnamectl set-hostname). Si /etc/hosts contient encore l'ancien, sudo peut afficher 'unable to resolve host'."
mcq user any \
	"What is a group used for on Linux?" \
	"À quoi sert un groupe sous Linux ?" \
	"Giving the same permissions to several users at once" \
	"Donner les mêmes droits à plusieurs utilisateurs à la fois" \
	"Letting several users share the same password" \
	"Permettre à plusieurs utilisateurs de partager un mot de passe" \
	"Limiting the number of users connected at the same time" \
	"Limiter le nombre d'utilisateurs connectés en même temps" \
	"Storing the home folders of several users together" \
	"Ranger ensemble les dossiers personnels de plusieurs utilisateurs" \
	"Files have permissions for owner, group and others, and some rules target groups (%sudo in sudoers). A user has one primary group and any number of secondary groups." \
	"Les fichiers ont des droits pour le propriétaire, le groupe et les autres, et certaines règles visent un groupe (%sudo dans sudoers). Un utilisateur a un groupe primaire et des groupes secondaires."

# --- Partitions and LVM
mcq lvm any \
	"In which order is LVM built?" \
	"Dans quel ordre LVM est-il construit ?" \
	"Physical volumes, then a volume group, then logical volumes" \
	"Volumes physiques, puis groupe de volumes, puis volumes logiques" \
	"Logical volumes, then a volume group, then physical volumes" \
	"Volumes logiques, puis groupe de volumes, puis volumes physiques" \
	"A volume group, then physical volumes, then logical volumes" \
	"Groupe de volumes, puis volumes physiques, puis volumes logiques" \
	"Physical volumes, then logical volumes, then a volume group" \
	"Volumes physiques, puis volumes logiques, puis groupe de volumes" \
	"PV (disks or partitions) are put together in a VG (a pool of space), which is cut into LV (root, home, swap...). Commands: pvs, vgs, lvs." \
	"Les PV (disques ou partitions) sont réunis dans un VG (une réserve d'espace), découpé en LV (root, home, swap...). Commandes : pvs, vgs, lvs."
mcq lvm any \
	"What is the main advantage of LVM over classic partitions?" \
	"Quel est l'avantage principal de LVM sur des partitions classiques ?" \
	"Volumes can be resized easily and can span several disks" \
	"On redimensionne facilement les volumes, même sur plusieurs disques" \
	"The data is encrypted automatically, without a passphrase" \
	"Les données sont chiffrées automatiquement, sans phrase de passe" \
	"The data is always duplicated, so a disk failure is harmless" \
	"Les données sont toujours dupliquées, donc une panne de disque est sans effet" \
	"Reading and writing files is much faster than on a partition" \
	"La lecture et l'écriture sont bien plus rapides que sur une partition" \
	"LVM adds a flexible layer between the disks and the file systems (resizing, snapshots). It does not encrypt by itself: that is the job of LUKS." \
	"LVM ajoute une couche souple entre les disques et les systèmes de fichiers (redimensionnement, snapshots). Il ne chiffre pas tout seul : c'est le rôle de LUKS."
mcq lvm any \
	"In the partitioning shown in the subject, why is /boot outside the encrypted part?" \
	"Dans le partitionnement montré par le sujet, pourquoi /boot est-il hors de la partie chiffrée ?" \
	"The kernel must be loaded before the disk can be unlocked" \
	"Le noyau doit être chargé avant de pouvoir déverrouiller le disque" \
	"The files in /boot change too often to be encrypted" \
	"Les fichiers de /boot changent trop souvent pour être chiffrés" \
	"/boot is stored in RAM, so there is nothing to encrypt" \
	"/boot est stocké en RAM, il n'y a donc rien à chiffrer" \
	"The BIOS encrypts this partition with its own password" \
	"Le BIOS chiffre cette partition avec son propre mot de passe" \
	"The bootloader reads the kernel and the initramfs from /boot. The initramfs then asks for the passphrase and opens the LUKS partition that contains LVM." \
	"Le chargeur de démarrage lit le noyau et l'initramfs dans /boot. L'initramfs demande ensuite la phrase de passe et ouvre la partition LUKS qui contient LVM."

# --- sudo
mcq sudo any \
	"What is the purpose of sudo?" \
	"À quoi sert sudo ?" \
	"Running given commands as root, with your own password and a log" \
	"Lancer des commandes en root, avec son propre mot de passe et une trace" \
	"Opening a permanent root session protected by the root password" \
	"Ouvrir une session root permanente protégée par le mot de passe root" \
	"Making a normal user the owner of the system files they use" \
	"Rendre un utilisateur propriétaire des fichiers système qu'il utilise" \
	"Checking that a command is not dangerous before running it" \
	"Vérifier qu'une commande n'est pas dangereuse avant de la lancer" \
	"You do not share the root password, you give only the rights that are needed, and every action can be traced. 'su' opens a session with the password of the other user." \
	"On ne partage pas le mot de passe root, on ne donne que les droits nécessaires, et chaque action est traçable. 'su' ouvre une session avec le mot de passe de l'autre utilisateur."
mcq sudo any \
	"What does the secure_path rule do in sudoers?" \
	"À quoi sert la règle secure_path dans sudoers ?" \
	"sudo looks for commands in these folders, not in the user's PATH" \
	"sudo cherche les commandes dans ces dossiers, pas dans le PATH du user" \
	"The files in these folders can only be modified by using sudo" \
	"Les fichiers de ces dossiers ne sont modifiables qu'avec sudo" \
	"sudo can only be run when the user is inside one of these folders" \
	"sudo ne peut être lancé que depuis l'un de ces dossiers" \
	"The sudo logs are copied to each of these folders, for safety" \
	"Les logs de sudo sont copiés dans chacun de ces dossiers, par sécurité" \
	"Otherwise, a fake 'ls' placed in a folder of the user's PATH could be run as root." \
	"Sinon, un faux 'ls' placé dans un dossier du PATH de l'utilisateur pourrait être lancé en root."
mcq sudo any \
	"Why edit the sudo rules with visudo?" \
	"Pourquoi modifier les règles sudo avec visudo ?" \
	"It checks the syntax before saving: a mistake can block sudo" \
	"Il vérifie la syntaxe avant d'enregistrer : une erreur peut bloquer sudo" \
	"It is the only editor able to decrypt the sudoers file" \
	"C'est le seul éditeur capable de déchiffrer le fichier sudoers" \
	"It restarts the sudo service so that the rules are applied" \
	"Il redémarre le service sudo pour que les règles s'appliquent" \
	"It lets normal users edit the rules without being root" \
	"Il permet aux utilisateurs normaux de modifier les règles sans être root" \
	"For a separate file: visudo -f /etc/sudoers.d/<file>. sudo is not a service: the rules are read at each call." \
	"Pour un fichier séparé : visudo -f /etc/sudoers.d/<fichier>. sudo n'est pas un service : les règles sont lues à chaque appel."
mcq sudo any \
	"What does 'Defaults requiretty' do?" \
	"Que fait 'Defaults requiretty' ?" \
	"sudo only works from a real terminal session" \
	"sudo ne marche que depuis une vraie session de terminal" \
	"sudo asks for the password again for each command" \
	"sudo redemande le mot de passe à chaque commande" \
	"sudo shows every command on all the terminals" \
	"sudo affiche chaque commande sur tous les terminaux" \
	"sudo only accepts users connected through SSH" \
	"sudo n'accepte que les utilisateurs connectés en SSH" \
	"This is the TTY mode of the subject: a script or a service without a terminal (a cron job, a hacked web server) cannot use sudo." \
	"C'est le mode TTY du sujet : un script ou un service sans terminal (tâche cron, serveur web piraté) ne peut pas utiliser sudo."

# --- Firewall
mcq firewall debian \
	"What is UFW?" \
	"Qu'est-ce que UFW ?" \
	"A simple tool to manage the firewall rules of the kernel" \
	"Un outil simple pour gérer les règles de pare-feu du noyau" \
	"A service that encrypts all the network traffic of the server" \
	"Un service qui chiffre tout le trafic réseau du serveur" \
	"A program that detects and removes malware from the network" \
	"Un programme qui détecte et supprime les malwares du réseau" \
	"A proxy that hides the IP address of the server from clients" \
	"Un proxy qui cache l'adresse IP du serveur aux clients" \
	"Uncomplicated Firewall is a front-end for iptables / nftables. By default it denies incoming connections and allows outgoing ones; here, only port 4242 is open." \
	"Uncomplicated Firewall est une interface pour iptables / nftables. Par défaut, il refuse les connexions entrantes et autorise les sortantes ; ici, seul le port 4242 est ouvert."
mcq firewall rocky \
	"What is firewalld?" \
	"Qu'est-ce que firewalld ?" \
	"A service that manages the kernel firewall rules, using zones" \
	"Un service qui gère les règles de pare-feu du noyau, avec des zones" \
	"A service that encrypts all the network traffic of the server" \
	"Un service qui chiffre tout le trafic réseau du serveur" \
	"A program that detects and removes malware from the network" \
	"Un programme qui détecte et supprime les malwares du réseau" \
	"The part of SELinux that is responsible for network ports" \
	"La partie de SELinux qui s'occupe des ports réseau" \
	"It is a front-end for nftables. Each network interface belongs to a zone with its own rules. It is configured with firewall-cmd; --permanent keeps a rule after a reboot." \
	"C'est une interface pour nftables. Chaque interface réseau appartient à une zone qui a ses règles. On le configure avec firewall-cmd ; --permanent garde une règle après un redémarrage."
mcq firewall any \
	"Why close every port except 4242?" \
	"Pourquoi fermer tous les ports sauf le 4242 ?" \
	"A service that is not reachable cannot be attacked from outside" \
	"Un service non joignable ne peut pas être attaqué de l'extérieur" \
	"Each open port uses RAM, even when no service is listening" \
	"Chaque port ouvert utilise de la RAM, même sans service qui écoute" \
	"SSH stops working if another port is open at the same time" \
	"SSH arrête de fonctionner si un autre port est ouvert en même temps" \
	"Linux only accepts one open port for each network interface" \
	"Linux n'accepte qu'un seul port ouvert par interface réseau" \
	"This reduces the attack surface: a service started by mistake, or a vulnerable one, stays unreachable from the network." \
	"On réduit la surface d'attaque : un service lancé par erreur, ou vulnérable, reste injoignable depuis le réseau."

# --- SSH
mcq ssh any \
	"What is SSH?" \
	"Qu'est-ce que SSH ?" \
	"A protocol to control a remote machine over an encrypted connection" \
	"Un protocole pour contrôler une machine distante par une connexion chiffrée" \
	"A protocol that encrypts the files stored on the disk of the server" \
	"Un protocole qui chiffre les fichiers stockés sur le disque du serveur" \
	"A shell, like bash or zsh, reserved for the administrators" \
	"Un shell, comme bash ou zsh, réservé aux administrateurs" \
	"A firewall rule that only lets known machines connect" \
	"Une règle de pare-feu qui ne laisse passer que les machines connues" \
	"Secure Shell encrypts everything, including the password, unlike telnet. It also checks the identity of the server, and is used by scp, sftp and git." \
	"Secure Shell chiffre tout, y compris le mot de passe, contrairement à telnet. Il vérifie aussi l'identité du serveur, et sert à scp, sftp et git."
mcq ssh any \
	"Why forbid SSH connections as root?" \
	"Pourquoi interdire les connexions SSH en root ?" \
	"root exists everywhere and has all rights: it is the first target" \
	"root existe partout et a tous les droits : c'est la première cible" \
	"root has no home folder, so SSH cannot open a session for it" \
	"root n'a pas de dossier personnel, donc SSH ne peut pas ouvrir de session" \
	"The root password would be sent without encryption by SSH" \
	"Le mot de passe root serait envoyé sans chiffrement par SSH" \
	"Two users could not be connected if root were already connected" \
	"Deux utilisateurs ne pourraient pas se connecter si root l'était déjà" \
	"With PermitRootLogin no, an attacker must find a user name, its password, then get through sudo. Actions are also linked to a real person." \
	"Avec PermitRootLogin no, un attaquant doit trouver un nom d'utilisateur, son mot de passe, puis passer sudo. Les actions sont aussi liées à une vraie personne."
mcq ssh any \
	"With SSH keys, what is stored on the server?" \
	"Avec des clés SSH, qu'est-ce qui est stocké sur le serveur ?" \
	"The public key of the user" \
	"La clé publique de l'utilisateur" \
	"The private key of the user" \
	"La clé privée de l'utilisateur" \
	"Both keys of the user" \
	"Les deux clés de l'utilisateur" \
	"The hashed password of the key" \
	"Le mot de passe haché de la clé" \
	"It is in ~/.ssh/authorized_keys. The private key never leaves the client, which proves that it owns it by signing a message." \
	"Elle est dans ~/.ssh/authorized_keys. La clé privée ne quitte jamais le client, qui prouve qu'il la possède en signant un message."
mcq ssh any \
	"Which file sets the port the SSH server listens on?" \
	"Quel fichier définit le port d'écoute du serveur SSH ?" \
	"/etc/ssh/sshd_config" "=" \
	"/etc/ssh/ssh_config" "=" \
	"~/.ssh/authorized_keys" "=" \
	"/etc/hosts.allow" "=" \
	"sshd_config (with a d, for daemon) configures the server, ssh_config configures the client. Restart the service after a change." \
	"sshd_config (avec un d, pour daemon) configure le serveur, ssh_config configure le client. Il faut redémarrer le service après une modification."

# --- monitoring.sh and cron
mcq cron any \
	"What is cron?" \
	"Qu'est-ce que cron ?" \
	"A service that runs commands automatically at given times" \
	"Un service qui lance des commandes automatiquement à des moments donnés" \
	"A command that shows a message on all the open terminals" \
	"Une commande qui affiche un message sur tous les terminaux ouverts" \
	"A tool that measures how long each program takes to run" \
	"Un outil qui mesure le temps d'exécution de chaque programme" \
	"A service that keeps the clock of the server up to date" \
	"Un service qui garde l'horloge du serveur à l'heure" \
	"The jobs are written in a crontab ('crontab -e'). Showing a message on all the terminals is the job of wall." \
	"Les tâches sont écrites dans une crontab ('crontab -e'). Afficher un message sur tous les terminaux, c'est le rôle de wall."
mcq cron any \
	"The server starts at 14:03. When does a '*/10 * * * *' job first run?" \
	"Le serveur démarre à 14h03. Quand une tâche '*/10 * * * *' s'exécute-t-elle en premier ?" \
	"At 14:10" "À 14h10" \
	"At 14:13" "À 14h13" \
	"At 14:03" "À 14h03" \
	"At 15:00" "À 15h00" \
	"*/10 means every minute that is a multiple of 10 on the clock, not 10 minutes after the boot. To run at startup too, add an @reboot line; to count from the boot, add a delay (sleep) or use a systemd timer." \
	"*/10 veut dire chaque minute multiple de 10 de l'horloge, pas 10 minutes après le démarrage. Pour l'avoir aussi au démarrage, ajoute une ligne @reboot ; pour compter depuis le démarrage, ajoute un délai (sleep) ou utilise un timer systemd."
mcq cron any \
	"You are asked to stop monitoring.sh without modifying it. What do you do?" \
	"On te demande d'arrêter monitoring.sh sans le modifier. Que fais-tu ?" \
	"Comment out its lines in the crontab, or disable cron" \
	"Commenter ses lignes dans la crontab, ou désactiver cron" \
	"Remove its execution permission with chmod -x" \
	"Lui retirer le droit d'exécution avec chmod -x" \
	"Add 'exit 0' at the beginning of the script" \
	"Ajouter 'exit 0' au début du script" \
	"Rename the script so that cron cannot find it" \
	"Renommer le script pour que cron ne le trouve plus" \
	"The evaluator then restarts the server and checks that the script is still in the same place, with the same permissions and the same content." \
	"Le correcteur redémarre ensuite le serveur et vérifie que le script est toujours au même endroit, avec les mêmes droits et le même contenu."
mcq cron any \
	"What is the difference between a physical CPU and a vCPU?" \
	"Quelle est la différence entre un CPU physique et un vCPU ?" \
	"The first is a processor chip, the second a logical processor" \
	"Le premier est une puce, le second un processeur logique" \
	"The first belongs to the host, the second only exists in the cloud" \
	"Le premier appartient à l'hôte, le second n'existe que dans le cloud" \
	"The first runs the kernel, the second runs the user programs" \
	"Le premier exécute le noyau, le second les programmes utilisateur" \
	"There is no difference: both numbers are always the same" \
	"Il n'y a aucune différence : les deux nombres sont toujours égaux" \
	"One chip can have several cores, and each core several threads. In /proc/cpuinfo: distinct 'physical id' values for the chips, 'processor' lines for the vCPUs." \
	"Une puce peut avoir plusieurs coeurs, et chaque coeur plusieurs threads. Dans /proc/cpuinfo : les 'physical id' différents pour les puces, les lignes 'processor' pour les vCPU."

# --- Bonus
mcq bonus any \
	"In the WordPress bonus, what does each service do?" \
	"Dans le bonus WordPress, que fait chaque service ?" \
	"lighttpd serves the pages, PHP builds them, MariaDB stores the data" \
	"lighttpd sert les pages, PHP les génère, MariaDB stocke les données" \
	"lighttpd stores the data, PHP serves the pages, MariaDB builds them" \
	"lighttpd stocke les données, PHP sert les pages, MariaDB les génère" \
	"lighttpd builds the pages, PHP stores the data, MariaDB serves them" \
	"lighttpd génère les pages, PHP stocke les données, MariaDB les sert" \
	"lighttpd encrypts the pages, PHP serves them, MariaDB builds them" \
	"lighttpd chiffre les pages, PHP les sert, MariaDB les génère" \
	"lighttpd is the web server and passes .php requests to PHP through FastCGI. PHP runs WordPress, which reads articles and users in MariaDB." \
	"lighttpd est le serveur web et transmet les requêtes .php à PHP par FastCGI. PHP exécute WordPress, qui lit les articles et les utilisateurs dans MariaDB."
mcq bonus any \
	"Which services are forbidden for the free-choice bonus service?" \
	"Quels services sont interdits pour le service bonus au choix ?" \
	"NGINX and Apache2" "NGINX et Apache2" \
	"Fail2ban and Netdata" "Fail2ban et Netdata" \
	"FTP and mail servers" "Les serveurs FTP et mail" \
	"Docker and Redis" "Docker et Redis" \
	"Any other useful service is accepted, if you can explain how it works and why you chose it. Open its port in the firewall only if it needs one." \
	"Tout autre service utile est accepté, si tu sais expliquer son fonctionnement et ton choix. N'ouvre son port dans le pare-feu que s'il en a besoin."

# --- Demonstrations
demo vm any \
	"Show that signature.txt matches your virtual disk, and that the VM has no snapshot." \
	"Montre que signature.txt correspond à ton disque virtuel, et que la VM n'a pas de snapshot." \
	"On the host, with the VM off:
- Linux: sha1sum <vm>.vdi | macOS: shasum <vm>.vdi | UTM: shasum <vm>.utm/Images/disk-0.qcow2 | Windows: certUtil -hashfile <vm>.vdi sha1
- compare with signature.txt using diff, not by eye
- the Snapshots tab is empty at the start; one snapshot can then be made for the defense, and deleted at the end" \
	"Sur l'hôte, VM éteinte :
- Linux : sha1sum <vm>.vdi | macOS : shasum <vm>.vdi | UTM : shasum <vm>.utm/Images/disk-0.qcow2 | Windows : certUtil -hashfile <vm>.vdi sha1
- comparer avec signature.txt avec diff, pas à l'oeil
- l'onglet Snapshots est vide au début ; un snapshot peut ensuite être créé pour la soutenance, et supprimé à la fin"
demo os debian \
	"Show the OS of the VM, that there is no graphical interface, and that UFW, SSH and AppArmor are running." \
	"Montre l'OS de la VM, l'absence d'interface graphique, et que UFW, SSH et AppArmor tournent." \
	"- cat /etc/os-release (latest stable Debian)
- ls /usr/bin/*session (no graphical session), and a text login at startup
- sudo ufw status
- sudo systemctl status ssh
- sudo aa-status" \
	"- cat /etc/os-release (dernière Debian stable)
- ls /usr/bin/*session (pas de session graphique), et une connexion en mode texte au démarrage
- sudo ufw status
- sudo systemctl status ssh
- sudo aa-status"
demo os rocky \
	"Show the OS of the VM, that there is no graphical interface, and that firewalld, SSH and SELinux are running." \
	"Montre l'OS de la VM, l'absence d'interface graphique, et que firewalld, SSH et SELinux tournent." \
	"- cat /etc/os-release (latest stable Rocky)
- ls /usr/bin/*session (no graphical session), and a text login at startup
- sudo firewall-cmd --state
- sudo systemctl status sshd
- sestatus (enabled, enforcing)" \
	"- cat /etc/os-release (dernière Rocky stable)
- ls /usr/bin/*session (pas de session graphique), et une connexion en mode texte au démarrage
- sudo firewall-cmd --state
- sudo systemctl status sshd
- sestatus (enabled, enforcing)"
demo password debian \
	"Create a new user with a valid password, and show the files where you set the password policy." \
	"Crée un nouvel utilisateur avec un mot de passe valide, et montre les fichiers où tu as mis la politique de mot de passe." \
	"- sudo adduser <name>; a weak password must be refused
- /etc/login.defs: PASS_MAX_DAYS 30, PASS_MIN_DAYS 2, PASS_WARN_AGE 7
- /etc/pam.d/common-password or /etc/security/pwquality.conf: minlen=10, ucredit=-1, lcredit=-1, dcredit=-1, maxrepeat=3, usercheck=1 (or reject_username, only in the PAM file), difok=7, enforce_for_root
- sudo chage -l <name>: 30 / 2 / 7, also for root and your own user" \
	"- sudo adduser <nom> ; un mot de passe faible doit être refusé
- /etc/login.defs : PASS_MAX_DAYS 30, PASS_MIN_DAYS 2, PASS_WARN_AGE 7
- /etc/pam.d/common-password ou /etc/security/pwquality.conf : minlen=10, ucredit=-1, lcredit=-1, dcredit=-1, maxrepeat=3, usercheck=1 (ou reject_username, seulement dans le fichier PAM), difok=7, enforce_for_root
- sudo chage -l <nom> : 30 / 2 / 7, aussi pour root et ton propre utilisateur"
demo password rocky \
	"Create a new user with a valid password, and show the files where you set the password policy." \
	"Crée un nouvel utilisateur avec un mot de passe valide, et montre les fichiers où tu as mis la politique de mot de passe." \
	"- sudo useradd <name>, then sudo passwd <name>; a weak password must be refused
- /etc/login.defs: PASS_MAX_DAYS 30, PASS_MIN_DAYS 2, PASS_WARN_AGE 7
- /etc/security/pwquality.conf: minlen=10, ucredit=-1, lcredit=-1, dcredit=-1, maxrepeat=3, usercheck=1, difok=7, enforce_for_root
- sudo chage -l <name>: 30 / 2 / 7, also for root and your own user" \
	"- sudo useradd <nom>, puis sudo passwd <nom> ; un mot de passe faible doit être refusé
- /etc/login.defs : PASS_MAX_DAYS 30, PASS_MIN_DAYS 2, PASS_WARN_AGE 7
- /etc/security/pwquality.conf : minlen=10, ucredit=-1, lcredit=-1, dcredit=-1, maxrepeat=3, usercheck=1, difok=7, enforce_for_root
- sudo chage -l <nom> : 30 / 2 / 7, aussi pour root et ton propre utilisateur"
demo user any \
	"Show that your user is in the groups sudo and user42. Then create the group 'evaluating' and add the new user to it." \
	"Montre que ton utilisateur est dans les groupes sudo et user42. Crée ensuite le groupe 'evaluating' et ajoutes-y le nouvel utilisateur." \
	"- groups <login> (or: getent group sudo user42)
- sudo groupadd evaluating
- sudo usermod -aG evaluating <name>
- getent group evaluating" \
	"- groups <login> (ou : getent group sudo user42)
- sudo groupadd evaluating
- sudo usermod -aG evaluating <nom>
- getent group evaluating"
demo user any \
	"Change the hostname to <evaluator's login>42, restart, show the result, then put the original one back." \
	"Remplace le hostname par <login du correcteur>42, redémarre, montre le résultat, puis remets l'original." \
	"- hostnamectl: it must be <your login>42 at first
- sudo hostnamectl set-hostname <new>42
- sudo nano /etc/hosts: replace the old name
- sudo reboot, then hostname
- same steps to restore it. If the new name is lost after the reboot, the evaluation stops" \
	"- hostnamectl : au début, ce doit être <ton login>42
- sudo hostnamectl set-hostname <nouveau>42
- sudo nano /etc/hosts : remplacer l'ancien nom
- sudo reboot, puis hostname
- mêmes étapes pour le restaurer. Si le nouveau nom est perdu après le redémarrage, l'évaluation s'arrête"
demo lvm any \
	"Show the partitions of the VM. Point out what is encrypted and what is managed by LVM." \
	"Montre les partitions de la VM. Indique ce qui est chiffré et ce qui est géré par LVM." \
	"- lsblk
- TYPE 'crypt': the unlocked LUKS partition; TYPE 'lvm': the logical volumes inside it (at least 2)
- compare with the example of the subject; the sizes are free, but be ready to justify them
- more details: sudo pvs, sudo vgs, sudo lvs" \
	"- lsblk
- TYPE 'crypt' : la partition LUKS déverrouillée ; TYPE 'lvm' : les volumes logiques à l'intérieur (au moins 2)
- comparer avec l'exemple du sujet ; les tailles sont libres, mais sois prêt à les justifier
- plus de détails : sudo pvs, sudo vgs, sudo lvs"
demo sudo any \
	"Add the new user to the sudo group, and show the sudo rules asked by the subject." \
	"Ajoute le nouvel utilisateur au groupe sudo, et montre les règles sudo demandées par le sujet." \
	"- sudo usermod -aG sudo <name>, then getent group sudo
- sudo cat /etc/sudoers.d/<your file> (or sudo visudo):
passwd_tries=3, badpass_message=\"...\", logfile / iolog_dir in /var/log/sudo, log_input, log_output, requiretty, secure_path=\"...\"
- enter a wrong password 3 times to show the custom message" \
	"- sudo usermod -aG sudo <nom>, puis getent group sudo
- sudo cat /etc/sudoers.d/<ton fichier> (ou sudo visudo) :
passwd_tries=3, badpass_message=\"...\", logfile / iolog_dir dans /var/log/sudo, log_input, log_output, requiretty, secure_path=\"...\"
- entrer 3 fois un mauvais mot de passe pour montrer le message personnalisé"
demo sudo any \
	"Show that the commands run with sudo are logged, with their inputs and outputs." \
	"Montre que les commandes lancées avec sudo sont enregistrées, avec leurs entrées et sorties." \
	"- sudo ls /var/log/sudo: the folder exists and has at least one file
- run a command, for example: sudo ls /root
- read the log again: the new command must be there
- the inputs / outputs can be replayed with sudo sudoreplay -d <iolog_dir> <TSID>" \
	"- sudo ls /var/log/sudo : le dossier existe et contient au moins un fichier
- lancer une commande, par exemple : sudo ls /root
- relire le log : la nouvelle commande doit y être
- les entrées / sorties peuvent être rejouées avec sudo sudoreplay -d <iolog_dir> <TSID>"
demo firewall debian \
	"List the active UFW rules, open port 8080, show it, then delete the rule." \
	"Liste les règles UFW actives, ouvre le port 8080, montre-le, puis supprime la règle." \
	"- sudo ufw status numbered (only 4242, plus the bonus ports)
- sudo ufw allow 8080
- sudo ufw status numbered
- sudo ufw delete <number>, twice: there is one rule for IPv4 and one for IPv6, and the numbers change after each deletion (or: sudo ufw delete allow 8080)" \
	"- sudo ufw status numbered (seulement 4242, plus les ports des bonus)
- sudo ufw allow 8080
- sudo ufw status numbered
- sudo ufw delete <numéro>, deux fois : il y a une règle IPv4 et une IPv6, et les numéros changent après chaque suppression (ou : sudo ufw delete allow 8080)"
demo firewall rocky \
	"List the active firewalld rules, open port 8080, show it, then delete the rule." \
	"Liste les règles firewalld actives, ouvre le port 8080, montre-le, puis supprime la règle." \
	"- sudo firewall-cmd --list-all (only 4242, plus the bonus ports; the default 'ssh' and 'cockpit' services should be removed)
- sudo firewall-cmd --add-port=8080/tcp
- sudo firewall-cmd --list-ports
- sudo firewall-cmd --remove-port=8080/tcp
- with --permanent, --reload is needed to apply the change" \
	"- sudo firewall-cmd --list-all (seulement 4242, plus les ports des bonus ; les services par défaut 'ssh' et 'cockpit' doivent être retirés)
- sudo firewall-cmd --add-port=8080/tcp
- sudo firewall-cmd --list-ports
- sudo firewall-cmd --remove-port=8080/tcp
- avec --permanent, il faut --reload pour appliquer le changement"
demo ssh any \
	"Connect with SSH as the new user, show that only port 4242 is used, and that root is refused." \
	"Connecte-toi en SSH avec le nouvel utilisateur, montre que seul le port 4242 est utilisé, et que root est refusé." \
	"- from the host: ssh <name>@localhost -p 4242 (with NAT, host port 4242 is forwarded to the VM; with a bridge, use the IP of the VM)
- ssh root@localhost -p 4242: refused, even with the right password
- sudo grep -E 'Port|PermitRootLogin' /etc/ssh/sshd_config: Port 4242, PermitRootLogin no, both without a #
- sudo ss -tlnp: sshd listens only on 4242" \
	"- depuis l'hôte : ssh <nom>@localhost -p 4242 (en NAT, le port 4242 de l'hôte est redirigé vers la VM ; en bridge, utilise l'IP de la VM)
- ssh root@localhost -p 4242 : refusé, même avec le bon mot de passe
- sudo grep -E 'Port|PermitRootLogin' /etc/ssh/sshd_config : Port 4242, PermitRootLogin no, les deux sans #
- sudo ss -tlnp : sshd n'écoute que sur 4242"
demo cron any \
	"Show the code of monitoring.sh and explain out loud how you get each value." \
	"Montre le code de monitoring.sh et explique à voix haute comment tu obtiens chaque valeur." \
	"You must be able to explain every command and every filter (grep, awk...). For example:
- architecture: uname -a | CPUs: /proc/cpuinfo or lscpu
- RAM: free | disk: df | CPU load: top, vmstat or /proc/stat
- last boot: who -b | LVM: lsblk | connections: ss -t
- users: who or users | IP and MAC: hostname -I, ip link
- sudo commands: /var/log/sudo or journalctl _COMM=sudo
- display on all the terminals: wall" \
	"Tu dois savoir expliquer chaque commande et chaque filtre (grep, awk...). Par exemple :
- architecture : uname -a | CPU : /proc/cpuinfo ou lscpu
- RAM : free | disque : df | charge CPU : top, vmstat ou /proc/stat
- dernier démarrage : who -b | LVM : lsblk | connexions : ss -t
- utilisateurs : who ou users | IP et MAC : hostname -I, ip link
- commandes sudo : /var/log/sudo ou journalctl _COMM=sudo
- affichage sur tous les terminaux : wall"
demo cron any \
	"Make monitoring.sh run every minute. Then stop it from running, even after a reboot, without modifying the script." \
	"Fais tourner monitoring.sh toutes les minutes. Empêche-le ensuite de se lancer, même après un redémarrage, sans modifier le script." \
	"- sudo crontab -e: replace */10 * * * * with * * * * * ; the values must change between two displays
- to stop it: comment out its lines, @reboot included (or: sudo systemctl disable --now cron; the service is called crond on Rocky)
- sudo reboot, then ls -l on the script: same place, same permissions, same content" \
	"- sudo crontab -e : remplacer */10 * * * * par * * * * * ; les valeurs doivent changer entre deux affichages
- pour l'arrêter : commenter ses lignes, @reboot compris (ou : sudo systemctl disable --now cron ; le service s'appelle crond sur Rocky)
- sudo reboot, puis ls -l sur le script : même endroit, mêmes droits, même contenu"
demo bonus any \
	"Show your WordPress site and your free-choice service. Explain what the service does and why you chose it." \
	"Montre ton site WordPress et ton service au choix. Explique ce que fait le service et pourquoi tu l'as choisi." \
	"- WordPress opens in the browser of the host, and only uses lighttpd, MariaDB and PHP
- the extra service is running (systemctl status <service>) and is useful on this server
- the firewall only has the extra ports that are really needed
- reminder: the bonus is only graded if the mandatory part is perfect" \
	"- WordPress s'ouvre dans le navigateur de l'hôte, et n'utilise que lighttpd, MariaDB et PHP
- le service en plus tourne (systemctl status <service>) et est utile sur ce serveur
- le pare-feu n'a que les ports supplémentaires vraiment nécessaires
- rappel : les bonus ne sont notés que si la partie obligatoire est parfaite"

# --------------------------------- Selection -------------------------------- #
# Concepts: one random question per topic. Demonstrations: N_DEMO random topics,
# one random task in each, plus the bonus. Both keep the order of the defense.
TOPICS="vm os mac password user lvm sudo firewall ssh cron"
[ "$BONUS" = 1 ] && TOPICS="$TOPICS bonus"

# pick <topic> <topics of the bank...>: adds a random index of the topic to PICK
pick() {
	local want=$1 i=0 found=()
	shift
	for x in "$@"; do
		[ "$x" = "$want" ] && found[${#found[@]}]=$i
		i=$(( i + 1 ))
	done
	if [ "$ALL" = 1 ]; then
		PICK=("${PICK[@]}" "${found[@]}")
	else
		PICK[${#PICK[@]}]=${found[RANDOM % ${#found[@]}]}
	fi
}

PICK=()
for tp in $TOPICS; do pick "$tp" "${Q_TOPIC[@]}"; done
QUIZ=("${PICK[@]}")

if [ "$ALL" = 1 ]; then
	chosen=" $TOPICS "
else
	shuffle vm os password user lvm sudo firewall ssh cron
	chosen=" ${SHUF[*]:0:$N_DEMO} bonus "
fi
PICK=()
for tp in $TOPICS; do
	[ "$tp" = mac ] && continue		# shown with the "os" demonstration
	case "$chosen" in *" $tp "*) pick "$tp" "${D_TOPIC[@]}" ;; esac
done
DEMOS=("${PICK[@]}")

# ---------------------------------- Defense --------------------------------- #
printf '\n'
t "${#QUIZ[@]} questions, then ${#DEMOS[@]} demonstrations. Type q to stop at any time." \
	"${#QUIZ[@]} questions, puis ${#DEMOS[@]} démonstrations. Tape q pour arrêter à tout moment."
printf '%s\n' "$T"

printf '\n%s== Concepts ==%s\n' "$B" "$N"
num=0
for q in "${QUIZ[@]}"; do
	num=$(( num + 1 ))
	topic_name "${Q_TOPIC[q]}"
	printf '\n%s[%d/%d] %s%s\n' "$CY" "$num" "${#QUIZ[@]}" "$T" "$N"
	wrap '  ' '  ' "${Q_TEXT[q]}"
	printf '\n'
	shuffle 0 1 2 3
	for i in 0 1 2 3; do
		case "$i" in 0) l=a ;; 1) l=b ;; 2) l=c ;; 3) l=d ;; esac
		case "${SHUF[i]}" in
			0) o=${Q_GOOD[q]}; right=$l ;;
			1) o=${Q_BAD1[q]} ;;
			2) o=${Q_BAD2[q]} ;;
			3) o=${Q_BAD3[q]} ;;
		esac
		wrap "    $l) " '       ' "$o"
	done
	printf '\n'
	while :; do
		t "  Answer (a/b/c/d, ? = I don't know) > " "  Réponse (a/b/c/d, ? = je ne sais pas) > "
		ask "$T"
		case "$REPLY" in
			A) REPLY=a ;; B) REPLY=b ;; C) REPLY=c ;; D) REPLY=d ;;
		esac
		case "$REPLY" in a|b|c|d|'?') break ;; esac
	done
	if [ "$REPLY" = "$right" ]; then
		N_GOOD=$(( N_GOOD + 1 ))
		t "Correct." "Correct."
		printf '  %s✓ %s%s\n' "$G" "$T" "$N"
	else
		N_BAD=$(( N_BAD + 1 ))
		revise "${Q_TOPIC[q]}"
		t "The right answer was" "La bonne réponse était"
		printf '  %s✗ %s %s)%s\n' "$R" "$T" "$right" "$N"
	fi
	wrap '    ' '    ' "${Q_WHY[q]}"
done

t "Demonstrations" "Démonstrations"
printf '\n%s== %s ==%s\n' "$B" "$T" "$N"
t "Do each task in your VM (or say the commands out loud), then compare." \
	"Fais chaque tâche dans ta VM (ou dis les commandes à voix haute), puis compare."
printf '  %s%s%s\n' "$D" "$T" "$N"
num=0
for q in "${DEMOS[@]}"; do
	num=$(( num + 1 ))
	topic_name "${D_TOPIC[q]}"
	printf '\n%s[%d/%d] %s%s\n' "$CY" "$num" "${#DEMOS[@]}" "$T" "$N"
	wrap '  ' '  ' "${D_TEXT[q]}"
	printf '\n'
	t "  Press Enter to see what is expected > " "  Appuie sur Entrée pour voir ce qui est attendu > "
	ask "$T"
	wrap '    ' '    ' "${D_WANT[q]}"
	printf '\n'
	while :; do
		t "  Did you do it without help? (y/n) > " "  As-tu réussi sans aide ? (o/n) > "
		ask "$T"
		case "$REPLY" in
			y|Y|o|O) N_DOK=$(( N_DOK + 1 )); break ;;
			n|N)     N_DKO=$(( N_DKO + 1 )); revise "${D_TOPIC[q]}"; break ;;
		esac
	done
done

finish 0
