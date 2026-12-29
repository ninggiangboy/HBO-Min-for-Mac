// The landing page in site/. Publish it with `cf deploy site`.
export default {
  worker: {
    name: "hbo-min",
    compatibilityDate: "2026-12-01",
    // Cloudflare creates the DNS record and certificate for it.
    domains: ["hbo-min.ninggiangboy.com"],
    // One public address only.
    workersDev: false,
    previewUrls: false,
  },
};
