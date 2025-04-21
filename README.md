# Team 11 NoName - Deployment Repository
Dit is de repository waar scripts + andere zaken en stappenplannen rond het deployen van onze applicatie naar Google Cloud zich zullen bevinden.

## Applicatie deployen
Om te beginnen met de applicatie te deployen, kan u start_deploy.sh oproepen vanuit de terminal. Het script zal indien nodig ook Google Cloud CLI op je machine installeren indien dat nog niet gebeurd is, en voert alle nodige stappen uit om de hosting van de applicatie op een goede manier te laten verlopen.

```
./start_deploy.sh
```

## Deployment verwijderen
Indien u de configuraties die gedaan zijn geweest door het start_deploy script wilt verwijderen kan u destroy.sh oproepen om deze configuraties ongedaan te maken. 
```
./destroy.sh
```

TODO: menu-systeem maken voor deployment/destruction?

## Startup.sh
Dit is het script dat zal meegegeven worden aan de VM instances in Google Cloud. Dit script zorgt dus voor de nodige initialisaties, IP table forwarding, building + running van de applicatie via de command line.