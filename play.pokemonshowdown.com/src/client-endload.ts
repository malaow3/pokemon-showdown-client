import { PS } from "./client-main.ts";
import { Dex } from "./battle-dex.ts";

// Strip the one-time ?refresh= cachebuster added by hardRefresh(), so the
// address bar (and any copied link) goes back to the canonical URL. Routing
// has already happened by now, and replaceState does not reload the page.
if (new URLSearchParams(document.location.search).has('refresh')) {
	const url = new URL(document.location.href);
	url.searchParams.delete('refresh');
	history.replaceState(history.state, '', url.toString());
}

PS.libsLoaded.loaded();
void Dex.loadTextData().then(() => PS.updateTranslatedText());
