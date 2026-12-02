# Lia

Lia aiuta a ricordare gli appuntamenti e a preparare ciò che serve prima di una visita. Legge un promemoria fittizio, mostra la frase originale e aggiunge all’agenda solo le attività confermate. Nella demo Anna e sua figlia Giulia usano due profili sullo stesso dispositivo.

## Avvio

Apri `Pulse224.xcodeproj` in Xcode 27.2. Seleziona lo schema `Pulse224` e un iPhone o un simulatore con iOS 26 o successivo. Lo schema produce **Lia.app**. Su un iPhone fisico serve la firma del proprio team Xcode.

Per la presentazione dal Mac del team, apri **Lia.app** nella cartella del progetto. La build locale richiede macOS 27 su Apple silicon. Puoi anche compilare dallo stesso schema scegliendo **My Mac**.

Per una nuova copia del progetto iOS, esegui `bash scripts/fetch-voice.sh` prima di compilare. Lo script scarica le dipendenze della voce neurale italiana e verifica i checksum. Il progetto le tiene fuori dal repository e mantengono le proprie licenze.

## Demo in 90 secondi

1. Apri **Uso Lia per me**. Se hai già provato la demo, da **Oggi → Impostazioni** puoi ripristinare i dati iniziali.
2. Apri **Chat → +** e scegli un PDF o una foto (oppure **Usa un documento di esempio**). Lia legge il documento sul dispositivo, mette in agenda le cose da fare giorno per giorno e risponde in chat citando le frasi originali. Farmaci, valori e diagnosi restano fuori.
3. Apri **Chat** e scrivi «Cosa devo fare prima del controllo?». Mostra come Lia collega l’attività al documento.
4. Apri l’attività da **Oggi** e scegli **Chiedi aiuto a Giulia → Invia richiesta**. Passa a Giulia dal menu con il nome in alto e rispondi **Ci penso io**. Torna ad Anna per vedere la risposta.
5. Se vuoi mostrare i promemoria locali, in **Oggi → Impostazioni → Prova un promemoria** puoi far comparire una notifica dopo cinque secondi.

Il PDF incluso, l’agenda, la chat e il passaggio tra profili si possono mostrare senza rete. Quando la trascrizione locale è disponibile puoi usare anche il microfono. La demo simula lo speaker esterno e la condivisione tra due dispositivi. Usa solo dati fittizi.

## Regole rispettate

Nessuna diagnosi, nessuna interpretazione di valori o sintomi, nessuna indicazione su farmaci, integratori o vaccini: per i dubbi Lia rimanda al medico, al farmacista o al SSN; per le emergenze al 112. Tutto gira sul dispositivo (Vision, Foundation Models, voce neurale locale). Solo dati fittizi.

## Licenza

Il codice originale di Lia è distribuito con la [PolyForm Noncommercial License 1.0.0](https://polyformproject.org/licenses/noncommercial/1.0.0). Le dipendenze di terze parti mantengono le proprie licenze.
