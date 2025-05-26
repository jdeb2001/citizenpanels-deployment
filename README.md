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