/// The bridge installs its functions in the page, and the `call…` scripts below use them. Change a
/// name or an argument in both places.
extension PageScripts {
    /// Argument: `path`. Every call returns the status and the body, both as text.
    public static let callGet = call("__hbominGet(path)")
    /// Arguments: `path`, `body`.
    public static let callPost = call("__hbominWrite('POST', path, body)")
    /// Argument: `path`.
    public static let callDelete = call("__hbominWrite('DELETE', path, '')")
    /// Arguments: `body`, `client`, `device`.
    public static let callPlayback = call("__hbominPlayback(body, client, device)")

    private static func call(_ function: String) -> String {
        "const r = await window.\(function); return [String(r.status), r.body];"
    }

    /// Lets the app read the catalog from inside the signed-in page. The page's own session
    /// headers are remembered in the page and reused there, so no token reaches the app.
    public static let apiBridge = """
    (() => {
      const host = location.hostname;
      if (!\(domainsJSON).some(d => host === d || host.endsWith('.' + d))) return;
      let api = null;
      // Account calls go to a different host from the catalog.
      let accounts = null;
      // The site's own table of which host answers which path. It asks for it on every page load.
      let routing = null;
      const originalFetch = window.fetch.bind(window);
      const remember = (url, headers) => {
        try {
          const u = new URL(url, location.href);
          if (u.pathname.startsWith('/cms/'))
            api = { origin: u.origin, headers: Object.fromEntries(new Headers(headers || {})) };
          if (u.pathname.startsWith('/users/')) accounts = u.origin;
        } catch (_) {}
      };

      const asksForRouting = url => {
        try { return new URL(url, location.href).pathname.endsWith('/headwaiter/v1/bootstrap'); } catch (_) { return false; }
      };
      const learnRouting = answer => {
        try {
          const table = typeof answer === 'string' ? JSON.parse(answer) : answer;
          if (table.endpoints && table.apiGroups) routing = table;
        } catch (_) {}
      };
      const routed = async path => {
        for (let i = 0; i < 50 && !routing; i++) await new Promise(r => setTimeout(r, 200));
        try {
          const group = routing.endpoints.find(e => path.startsWith(e.path)).apiGroup;
          const base = new URL(routing.apiGroups[group].baseUrl.replace(/\\{(\\w+)\\}/g, (all, name) => routing.routing[name] ?? all));
          const domain = host => host.split('.').slice(-2).join('.');
          // The session only ever goes to the service it came from.
          if (base.protocol !== 'https:' || domain(base.hostname) !== domain(new URL(api.origin).hostname)) return null;
          return base.origin + base.pathname.replace(/\\/+$/, '');
        } catch (_) { return null; }
      };

      const pageFetch = window.fetch;
      window.fetch = function (input, init) {
        const request = input instanceof Request ? input : null;
        const url = request ? request.url : String(input);
        remember(url, (init && init.headers) || (request && request.headers));
        const reply = pageFetch.apply(this, arguments);
        if (asksForRouting(url)) reply.then(r => r.clone().text()).then(learnRouting).catch(() => {});
        return reply;
      };

      const proto = XMLHttpRequest.prototype;
      const { open, send, setRequestHeader } = proto;
      proto.open = function (method, url) {
        this.__bridge = { url, headers: {} };
        return open.apply(this, arguments);
      };
      proto.setRequestHeader = function (name, value) {
        if (this.__bridge) this.__bridge.headers[name] = value;
        return setRequestHeader.apply(this, arguments);
      };
      proto.send = function () {
        if (this.__bridge) {
          remember(this.__bridge.url, this.__bridge.headers);
          if (asksForRouting(this.__bridge.url)) this.addEventListener('load', () => learnRouting(this.response));
        }
        return send.apply(this, arguments);
      };

      const ready = async () => { for (let i = 0; i < 100 && !api; i++) await new Promise(r => setTimeout(r, 200)); };

      // Asks for a stream as the device named by the two headers, with this page's own session.
      Object.defineProperty(window, '__hbominPlayback', { value: async (body, client, device) => {
        await ready();
        if (!api) return { status: 0, body: '' };
        const ids = (api.headers['x-device-info'] || '').split(';').pop().replace(/[\\s)]+$/, '').trim();
        const headers = { ...api.headers, 'content-type': 'application/json', 'x-disco-client': client,
                          'x-device-info': device.replace('{client}', ids) };
        const origin = api.origin.replace(/\\.any-[a-z]+\\./, '.any-any.');
        const response = await originalFetch(origin + '/any/playback/v1/playbackInfo',
                                             { method: 'POST', headers, body: body.replace('{deviceId}', ids.split('/')[0]),
                                               credentials: 'include' });
        return { status: response.status, body: await response.text() };
      } });

      const accountReady = async () => {
        await ready();
        for (let i = 0; i < 50 && !accounts; i++) await new Promise(r => setTimeout(r, 200));
      };

      Object.defineProperty(window, '__hbominGet', { value: async path => {
        const account = path.startsWith('/users/');
        await (account ? accountReady() : ready());
        if (!api || (account && !accounts)) return { status: 0, body: '' };
        const origin = account ? accounts : api.origin;
        const response = await originalFetch(origin + path, { headers: api.headers, credentials: 'include' });
        return { status: response.status, body: await response.text() };
      } });
      // The only things the app writes: the chosen profile, where the viewer got to, and what is in My List.
      const listed = /^\\/my-list\\/show\\/[\\w-]+$/;
      const writes = {
        '/users/me/profiles/switchProfile': () => accounts,
        '\(ProgressReport.path)': () => {
          const region = accounts && accounts.match(/\\.(?:beam|any)-([a-z]+)\\./);
          return region && accounts.replace(/\\/\\/[^.]+\\.(?:beam|any)-[a-z]+\\./, '//busy.any-' + region[1] + '.');
        },
      };
      Object.defineProperty(window, '__hbominWrite', { value: async (method, path, body) => {
        await accountReady();
        const origin = api && (listed.test(path) ? await routed(path) : method === 'POST' && writes[path] && writes[path]());
        if (!origin) return { status: 0, body: '' };
        const headers = body ? { ...api.headers, 'content-type': 'application/json' } : api.headers;
        const response = await originalFetch(origin + path, { method, headers, body: body || undefined, credentials: 'include' });
        return { status: response.status, body: await response.text() };
      } });
    })();
    """
}
