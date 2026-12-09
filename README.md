# WPlan

Painel de planejamento do casal: poupança do casamento (meta de ~R$ 50 mil até dez/2027), viagem ao Rio de Janeiro (~R$ 2 mil, de carro) e viagem internacional (até R$ 8 mil, 2ª semana de dezembro), com projeções, simulador de aportes e comparador de destinos (Chile, Bolívia, Argentina).

## Estrutura

- `www/index.html`: o app inteiro em um arquivo (HTML, CSS e JS, sem build).
- Dados salvos em `localStorage` do aparelho (aba Ajustes tem backup em JSON).

## Rodar

Abra `www/index.html` no navegador ou sirva a pasta: `npx serve www`.

## Gerar APK (Capacitor)

```bash
npm init -y
npm i @capacitor/core @capacitor/cli @capacitor/android
npx cap init WPlan com.wplan.app --web-dir www
npx cap add android
npx cap sync
npx cap open android   # Build > Build APK(s) no Android Studio
```

Antes do APK: trocar as fontes do Google Fonts por arquivos locais para funcionar offline (hoje há fallback do sistema).
