# Team 11 NoName - Deployment Repository
Deze repository bevat het nodige om een deployment van onze ASP.NET applicatie voor Integratieproject 1 te deployen naar Google Cloud. Hieronder verdere instructies om te helpen met het gebruik van deze scripts.

De belangrijkste scripts zijn de volgende 2:

## Applicatie deployen (start_deploy.sh)
Om te beginnen met de applicatie te deployen, kan u start_deploy.sh oproepen vanuit de terminal. Het script zal indien nodig ook Google Cloud CLI en verdere nodige dependencies zoals curl en jq op je machine installeren indien dat nog niet gebeurd is, en voert alle nodige stappen uit om een succesvolle deployment uit te voeren.

```
./start_deploy.sh
```

Let er wel op dat het script gebruik maakt van de Google Cloud Secret Manager voor bepaalde belangrijke API keys hierin te zetten. Indien deze scripts naar een andere omgeving geplaatst worden, moet hier wel rekening mee gehouden worden.

## Deployment verwijderen (destroy.sh)
Indien u de configuraties die gedaan zijn geweest door het start_deploy script wilt verwijderen kan u destroy.sh oproepen om deze configuraties ongedaan te maken. 
```
./destroy.sh
```

## Startup.sh
Dit is het script dat zal meegegeven worden aan de VM instances in Google Cloud. Dit script zorgt dus voor de nodige initialisaties, IP table forwarding, building + running van de applicatie via de command line.

## Upgrade.sh
Indien u de applicatie wilt upgraden naar de nieuwst beschikbare versie die op GitLab staat, kan je gebruik maken van dit script. Je kan deze ook gebruiken om een specifieke branch te kiezen die je wilt deployen.

´´´
./upgrade.sh {NAAM_BRANCH}
´´´

Dit script zal een rolling restart uitvoeren op de actieve instance group, waarmee binnen een paar minuutjes de nieuwe versie terug online staat. 