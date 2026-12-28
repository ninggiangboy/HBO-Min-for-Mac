extension PageScripts {
    public static let handlerName = "hbominCapture"

    /// Wraps fetch and XMLHttpRequest in the page. Only installed while recording is on.
    public static let captureHook = """
    (() => {
      const host = location.hostname;
      if (!\(domainsJSON).some(d => host === d || host.endsWith('.' + d))) return;
      const limit = 2000000;
      const send = m => { try { webkit.messageHandlers.\(handlerName).postMessage(m); } catch (_) {} };
      const textual = t => /json|x-www-form-urlencoded/i.test(t || '');
      const text = b => typeof b === 'string' ? b.slice(0, limit)
        : b instanceof URLSearchParams ? b.toString() : null;
      const formType = (b, t) => b instanceof URLSearchParams ? 'application/x-www-form-urlencoded' : t;

      const originalFetch = window.fetch;
      window.fetch = async function (input, init) {
        const response = await originalFetch.apply(this, arguments);
        try {
          const request = input instanceof Request ? input : null;
          const headers = new Headers((init && init.headers) || (request && request.headers) || {});
          const body = init && init.body;
          const responseType = response.headers.get('content-type') || '';
          const message = {
            method: (init && init.method) || (request && request.method) || 'GET',
            url: new URL(request ? request.url : String(input), location.href).href,
            status: response.status,
            requestHeaders: [...headers.keys()],
            requestType: formType(body, headers.get('content-type') || ''),
            requestBody: text(body),
            responseType,
          };
          if (textual(responseType)) {
            response.clone().text().then(t => send({ ...message, responseBody: t.slice(0, limit) }), () => send(message));
          } else {
            send(message);
          }
        } catch (_) {}
        return response;
      };

      const proto = XMLHttpRequest.prototype;
      const { open, send: xhrSend, setRequestHeader } = proto;
      proto.open = function (method, url) {
        this.__hbomin = { method, url: new URL(url, location.href).href, requestHeaders: [], requestType: '' };
        return open.apply(this, arguments);
      };
      proto.setRequestHeader = function (name, value) {
        if (this.__hbomin) {
          this.__hbomin.requestHeaders.push(name);
          if (name.toLowerCase() === 'content-type') this.__hbomin.requestType = value;
        }
        return setRequestHeader.apply(this, arguments);
      };
      proto.send = function (body) {
        const message = this.__hbomin;
        if (message) {
          this.addEventListener('loadend', () => {
            const responseType = this.getResponseHeader('content-type') || '';
            let responseBody = null;
            if (textual(responseType)) {
              if (this.responseType === '' || this.responseType === 'text') responseBody = this.responseText;
              else if (this.responseType === 'json') responseBody = JSON.stringify(this.response);
            }
            send({ ...message, status: this.status, requestType: formType(body, message.requestType),
                   requestBody: text(body), responseType,
                   responseBody: responseBody && responseBody.slice(0, limit) });
          });
        }
        return xhrSend.apply(this, arguments);
      };
    })();
    """
}
