# WPlan

App de planejamento financeiro do casal: caixinhas conjuntas e individuais, metas (viagem, casamento, casa, carro, reserva e livre) com benchs e previsão de custos, frequência de guardo, projeções e lembrete no dia do salário. Design system da WPlan (temas Off-white, Preto e Azul).

## Estrutura

- `www/`: o app (HTML, CSS e JS em um arquivo, sem build) e as fontes locais em `www/fonts/`.
- `mockup/`: cópia usada para prototipar no navegador.
- `android/`: projeto Android gerado pelo Capacitor (`com.wplan.app`).
- Os dados ficam no `localStorage` do aparelho. Ainda não há servidor: convites e avisos entre o casal são simulados.

## Rodar no navegador

```bash
npx serve www
```

## Gerar o APK

Requisitos: Node 22, Java 21 e Android SDK (plataforma 36).

```bash
npm install
npx cap sync android
cd android && ./gradlew assembleDebug
```

O APK sai em `android/app/build/outputs/apk/debug/app-debug.apk` (assinado com a chave de debug, bom para instalar direto no celular). Para publicar na Play Store é preciso gerar um build `release` assinado com uma chave própria.
