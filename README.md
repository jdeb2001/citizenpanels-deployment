# Integratieproject 1 - AJ 2024-2025
## Team 11: NoName - Deployment repository
## Naam: Jules Debbaut

Deze repository bevat het nodige om een deployment van onze ASP.NET applicatie voor Integratieproject 1 te deployen naar Google Cloud. Dit script verwacht dat u deze onder een Debian-based omgeving draait (Ubuntu, ...).
Hieronder verdere instructies om te helpen met het gebruik van deze scripts.

**BELANGRIJK**: Voor u begint met deployen, moet u een bestand genaamd ".env" voorzien lokaal in dezelfde folder als de scripts waarin de volgende zaken zich bevinden:
- **GITLAB_DEPLOY_USER**: De gebruikersnaam voor de deploy token die u op GitLab maakt.
- **GITLAB_DEPLOY_TOKEN**: De deploy token die gebruikt wordt om de gewenste repository binnen te halen en te builden op de Instance Group.
- **RESEND_TOKEN**: Een API-key van Resend, de email service die gebruikt wordt in ons project.
- **GEMINI_TOKEN**: Een Google Gemini API key.
- **GEMEENTE_API**: De API-key verkozen vanuit de gemeente, specifiek voor deze applicatie.
- **CLOUDFLARE_TOKEN**: Dit script maakt gebruik van de Cloudflare API om de juiste DNS-records toe te voegen aan het gelinkte Cloudflare domein.
- **CLOUDFLARE_ZONE_ID**: De Zone ID die bij uw domein hoort.

Een template van hoe dit bestand eruit moet zien, bevindt zich ook in de repository indien u het makkelijker vind.

Zodra u deze heeft en de .env file in dezelfde directory als de rest van deze bestanden zet, moet u ook nog zien dat u een Google Cloud Billing Account voorzien heeft in uw Google-account. U zal dan de ID van deze Billing Account uit de console moeten halen en in config.sh de **BILLING_ACCOUNT_ID** variabel veranderen naar de gewenste billing account. Eens u dit gedaan heeft, kan u beginnen met te deployen.

# Scripts
Er zijn een redelijk aantal helper-files aanwezig, maar er zijn eigenlijk maar een paar scripts die ter belang zijn voor de verschillende use-cases:

## Applicatie deployen (start_deploy.sh)
Om te beginnen met de applicatie te deployen, kan u start_deploy.sh oproepen vanuit de terminal, als volgt:

```
./start_deploy.sh
```
Het script zal controleren of het project dat u wilt gebruiken, al bestaat of niet. Indien dit niet het geval is, zal een nieuw project aangemaakt worden, en zal de billing account die meegegeven staat in **config.sh** aan dit project gekoppeld worden. Als het project al wel bestaat, zal de gekozen billing account gewoon toegevoegd worden aan dit project.
Het script zal indien nodig ook Google Cloud CLI en verdere nodige dependencies zoals curl en jq op je machine installeren indien dat nog niet gebeurd is, en voert alle nodige stappen uit om een succesvolle deployment uit te voeren: van het creëren van privé IP adressen voor gebruik op Google Cloud, tot het automatisch updaten van DNS-records op Cloudflare.

Indien u wenst de databank van de applicatie aan te raken, kan u bij dit script ook een extra password-argument meegeven: -p of --password.
```
./start_deploy.sh -p ASup3rS3cur3P4ssw0rd
```

## Deployment verwijderen (destroy.sh)
Indien u de configuraties die gedaan zijn geweest door het start_deploy script wilt verwijderen kan u destroy.sh oproepen om deze configuraties ongedaan te maken. 
```
./destroy.sh
```
Alles dat binnen het gespecifieerde project zich bevindt zal worden verwijderd.

## Startup.sh
Dit is het script dat zal meegegeven worden aan de Compute Engine VM instanties in Google Cloud. Dit script zorgt dus voor de nodige initialisaties, IP table forwarding, ophalen van verschillende keys, building + aanmaken van een systemd service voor het runnen van de applicatie. Deze hoef je dus niet lokaal uit te voeren.

## Upgrade.sh
Indien u de applicatie wilt upgraden naar de nieuwst beschikbare versie die op GitLab staat, kan u gebruik maken van dit script. Je kan deze ook gebruiken om een specifieke branch te kiezen die je wilt deployen.

```
./upgrade.sh {NAAM_BRANCH}
```

Dit script zal de huidige instance-group verwijzen naar de nieuwe template die gemaakt wordt door onze branch te selecteren, daarna zullen de virtuele machines 1 voor 1 vervangen worden door nieuwe virtuele machines vanuit de nieuwe instance template. 

## Force Delete Google Cloud DNS Zone

Indien u wenst de DNS zone volledig uit uw project te verwijderen, kan u gebruik maken van **force_delete_dns.sh**. Deze verwijdert alle records uit de Google Cloud DNS zone en verwijdert de zone ook volledig.

```
./force_delete_dns.sh
```

# Eigen configuratie
Configuratie van zaken die op Google Cloud zelf gemaakt worden, kan je zelf aanpassen in config.sh. Hieronder een overview van al de verschillende variabelen en waarvoor ze nodig zijn:

## Project configuration settings
**PROJECT_ID**: Een unieke ID voor uw project op Google Cloud.
**PROJECT_NAME**: De displayname die gegeven wordt aan dit project.
**BILLING_ACCOUNT_ID**: De ID van de billing account die u wenst te gebruiken op Google Cloud.
**ORGANIZATION_ID**: De ID van de organisatie waaronder uw Google Cloud ID valt.
**ZONE**: Een specifieke datacenter waarin je kan kiezen om bepaalde zaken in te laten draaien. Raadpleeg de Google Cloud documentatie voor de beschikbare zones. In deze configuratie staat deze op **europe-west1-b** ingesteld.
**REGION**: Een regio die je kan instellen voor de compute engine instances, SQL databank en andere zaken in te laten draaien. Meeste zaken zoals de Compute Engine instances en de SQL databank zijn regionaal gedeployed, dus in het geval dat één bepaalde zone een probleem heeft, kan er teruggevallen worden op een andere zone.
**CURRENT_ACCOUNT**: Deze haalt de huidig ingelogde gebruiker op Google Cloud CLI op.

# Compute Engine
**VM_NAME**: Basisnaam voor VM-instanties.
**MACHINE_TYPE**: Het type van VMs dat u wilt draaien, standaard heb ik hier gekozen voor e2-medium.
**IMAGE_TYPE**: Het besturingssysteem image op Google Cloud dat we gaan gebruiken om op de VMs te draaien. Ik heb hier voor Debian 12 gekozen. Indien u deze wilt veranderen, moet u zien dat het besturingssysteem dat u gebruikt gebaseerd is op Debian.
**IMAGE_PROJECT**: Project waaruit deze image komt.
**INSTANCE_GROUP_NAME**: De naam van de Instance Group, dat is de alomgevende naam van de VMs die je opdraait binnen een groep.
**INSTANCE_TEMPLATE_NAME**: De naam van de template die de Instance Group binnenlaadt om zich te configureren. Hierbij gebruiken we de Metadata Service om verschillende zaken aan te geven die van belang zijn bij het deployen van onze applicatie. Ook zal er gebruik gemaakt worden van deze template door de autoscaler, wanneer deze nieuwe VMs opstart.
**INSTANCE_GROUP_SIZE**: De maximum grootte van de Instance Group.
**BASE_INSTANCE_NAME**: Een basis naam voor elke VM in de Instance Group waaraan deze naam samen met een unieke ID aan meegegeven wordt.
**TARGET_TAG**: Netwerk tag voor de firewall rules/load balancer.

# Virtual Private Cloud settings
**NETWORK**: Het netwerk dat we gebruiken voor onze databank + VMs + Redis om privéadressering te voorzien
**SERVICE**: Markeert Google's networking service
**RANGE_NAME**: Naam van het subnet binnen de VPC.
**CIDR**: De structuur van hoe de privé IP adressen eruit moeten zien, samen met een subnetmasker om te bepalen hoeveel devices hiervan gebruik kunnen maken. Bijvoorbeeld: 10.10.0.0/16

# Health Check settings
**HEALTH_CHECK_NAME**: De naam van de Health Check.

# DB configuratie
**SQL_INSTANCE_NAME**: De naam van de PostgreSQL instantie die we opdraaien.
**DATABASE_NAME** De naam van de databank die we binnen deze PostgreSQL instantie gaan aanmaken.
**DB_TIER**: Het type van databank dat we gaan gebruiken. Wegens hoge kosten met andere types, heb ik hier gekozen voor db-f1-micro. Raadpleeg de Google Cloud documentatie voor de andere beschikbare types, deze kan u hier gewoon inpluggen.
**DB_VERSION**: De databank versie. Wij gebruiken PostgreSQL 16 op deze databank wegens dit de requirement was.
**DB_EDITION**: Google Cloud voorziet 2 verschillende Postgres edities: Enterprise en Enterprise Plus. De laatste voorziet een heleboel extra opties om gebruik te maken van backups, maar presenteert een veel hogere kost met zich mee.
**DB_USER_NAME**: De naam van de gebruiker die gebruikt wordt door de .NET applicatie om in te loggen op de databank.
**DB_PASSWORD_SECRET**: De naam van de secret in Google Cloud Secret Manager waarin het wachtwoord van **DB_USER_NAME** wordt in bijgehouden.
**DB_AVAILABILITY_TYPE**: Bepaalt in welk opzicht de databank beschikbaar gesteld wordt. Deze staat by default op REGIONAL ingesteld hier.

## HTTPS configuratie
**CERTIFICATE_NAME**: De naam van het SSL certificaat dat aangemaakt wordt in Certificate Manager.
**CERT_MAP_NAME**: De naam van de Certificate Map die in het Certificate Manager-certificaat zit.
**MAP_ENTRY_NAME**: Entry voor het apex-domein. In deze configuratie was dit certificaat hiermee al deels voorbereid op multi-tenancy.
**APEX_MAP_ENTRY_NAME**: Entry voor het root-domein
**TARGET_HTTPS_PROXY**: Naam van de HTTPS proxy
**HTTPS_FORWARDING_RULE_NAME**: Naam van de globale HTTPS forwarding rule
**HTTPS_PROXY_NAME**: Naam van de HTTPS Proxy.
**BACKEND_SERVICE_NAME**: Naam van de backend service die gekoppeld staat aan deze proxy.

## DNS configuratie
**DNS_NAME**: Uw domeinnaam.
**DNS_AUTH_NAME**: Naam van de authoritative name server record.
**ZONE_NAME**: Interne naam voor je DNS-zone.
**RECORD_BASE**: Basis A-record.
**RECORD_WILDCARD**: Wildcard record. Voorzien voor multitenancy implementatie.
**DNS_ZONE_DESCRIPTION**: Korte beschrijving van de DNS-zone.
**TTL**: Time-to-live in seconden.

## Backend configuratie
**LB_IP_NAME**: De naam van de Load Balancer.
URL_MAP: Naam van de URL-map voor routing.
**HTTP_FIREWALL_RULE**: Naam van de HTTP firewall regel.
**HTTP_FIREWALL_RULE_DESCRIPTION**: Extra toelichting bij deze firewall regel.
**FIREWALL_SOURCE_RANGE**: Toegestane IP-ranges bij deze firewall regel.

### Autoscaling
**MAX_NUM_REPLICAS**: Het maximum aantal instanties bij autoscaling.
**MAX_SURGE**: Maximaal aantal nieuwe instanties bij een rolling update.
**MAX_UNAVAILABLE**: Maximaal aantal instanties die uigeschakeld mogen zijn bij een update.


### Branch
**GIT_BRANCH**: De standaard branch die gekozen wordt voor het deployen en bij het upgraden (bijvoorbeeld main).

### Bucket configuratie
**BUCKET_LOCATION**: Regio waar de Storage Bucket zal gehost worden.
**BUCKET_NAME**: Een unieke Cloud Bucket naam.
**SERVICE_ACCOUNT_NAME**: De naam van de service account die gebruikt wordt voor toegang tot de storage bucket.
**SERVICE_ACCOUNT_EMAIL**: E-mail van deze service account.

### Redis Memorystore
**REDIS_INSTANCE_NAME**: De naam van de Redis Memorystore instantie.
**REDIS_TIER:** Het type van Redis Memorystore dat we gebruiken. Standaard op basic.
**REDIS_SIZE**: Grootte van de memorystore. Standaard op 1GB.
**REDIS_VERSION**: Redis-versie, standaard Redis 7.0
**REDIS_CONNECT_MODE**: DIRECT_PEERING of PRIVATE_SERVICE_ACCESS
**REDIS_DISPLAY_NAME**: Leesbare naam voor de Redis Memorystore in de Console.
**REDIS_AUTH_SECRET**: Naam van de secret waarin het Redis-wachtwoord staat.

## Overige
**DOTENV_SECRET_NAME**: Secret Manager naam voor de .env file.

