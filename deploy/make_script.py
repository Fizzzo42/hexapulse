# Builds deploy.js (script upload with assets completion JWT from r3.json)
import json
cj=json.load(open('r3.json'))['result']['jwt']
code=open('worker.js').read()
meta={"main_module":"worker.js","compatibility_date":"2026-10-24","bindings":[{"type":"assets","name":"ASSETS"}],
      "assets":{"jwt":cj,"config":{"html_handling":"auto-trailing-slash","not_found_handling":"none"}}}
open('deploy.js','w').write(f"""async () => {{
  const code = {json.dumps(code)};
  const metadata = {json.dumps(meta)};
  const b = `----hp${{Date.now()}}`;
  const body = [`--${{b}}`, 'Content-Disposition: form-data; name="metadata"', 'Content-Type: application/json', '', JSON.stringify(metadata),
    `--${{b}}`, 'Content-Disposition: form-data; name="worker.js"; filename="worker.js"', 'Content-Type: application/javascript+module', '', code, `--${{b}}--`, ''].join("\\r\\n");
  const r = await cloudflare.request({{method:'PUT', path:`/accounts/${{accountId}}/workers/scripts/hexapulse`, body, contentType:`multipart/form-data; boundary=${{b}}`, rawBody:true}});
  const s = await cloudflare.request({{method:'POST', path:`/accounts/${{accountId}}/workers/scripts/hexapulse/subdomain`, body:{{enabled:true, previews_enabled:false}}}});
  return {{deploy: {{success:r.success, id:r.result && r.result.id, has_assets:r.result && r.result.has_assets}}, subdomain: s.result}};
}}""")
print("ok")
