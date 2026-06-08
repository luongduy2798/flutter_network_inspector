import 'dart:async';
import 'dart:convert';
import 'dart:io';

Future<void> main(List<String> args) async {
  final port = _readPort(args);
  final store = _NetworkStore();
  final HttpServer server;
  try {
    server = await HttpServer.bind(InternetAddress.anyIPv4, port);
  } on SocketException catch (error) {
    stderr.writeln(
      'Could not start Flutter Network Inspector on port $port: ${error.message}',
    );
    stderr.writeln(
      'Try another port: dart run flutter_network_inspector:server --port ${port + 1}',
    );
    stderr.writeln('Or free the port: lsof -ti tcp:$port | xargs kill');
    exitCode = 1;
    return;
  }

  stdout.writeln(
    'Flutter Network Inspector running at http://localhost:${server.port}',
  );

  await for (final request in server) {
    unawaited(_handleRequest(request, store));
  }
}

int _readPort(List<String> args) {
  final index = args.indexOf('--port');
  if (index >= 0 && index + 1 < args.length) {
    return int.tryParse(args[index + 1]) ?? 8788;
  }
  for (final arg in args) {
    if (arg.startsWith('--port=')) {
      return int.tryParse(arg.substring('--port='.length)) ?? 8788;
    }
  }
  return 8788;
}

Future<void> _handleRequest(HttpRequest request, _NetworkStore store) async {
  _setCors(request.response);

  if (request.method == 'OPTIONS') {
    request.response.statusCode = HttpStatus.noContent;
    await request.response.close();
    return;
  }

  try {
    final path = request.uri.path;
    if (request.method == 'POST' && path == '/api/events') {
      final text = await utf8.decoder.bind(request).join();
      final payload = jsonDecode(text);
      if (payload is Map) store.add(Map<String, Object?>.from(payload));
      _json(request.response, {'ok': true});
      return;
    }

    if (request.method == 'GET' && path == '/api/entries') {
      _json(request.response, {
        'entries': store.entries,
        'websockets': store.webSockets,
      });
      return;
    }

    if (request.method == 'POST' && path == '/api/clear') {
      store.clear();
      _json(request.response, {'ok': true});
      return;
    }

    if (request.method == 'GET' && (path == '/' || path == '/index.html')) {
      request.response.headers.contentType = ContentType.html;
      request.response.write(_indexHtml);
      await request.response.close();
      return;
    }

    request.response.statusCode = HttpStatus.notFound;
    request.response.write('Not found');
    await request.response.close();
  } catch (error) {
    request.response.statusCode = HttpStatus.internalServerError;
    _json(request.response, {'ok': false, 'error': error.toString()});
  }
}

void _setCors(HttpResponse response) {
  response.headers
    ..set('access-control-allow-origin', '*')
    ..set('access-control-allow-methods', 'GET,POST,OPTIONS')
    ..set('access-control-allow-headers', 'content-type');
}

void _json(HttpResponse response, Object payload) {
  response.headers.contentType = ContentType.json;
  response.write(jsonEncode(payload));
  unawaited(response.close());
}

class _NetworkStore {
  final List<Map<String, Object?>> entries = [];
  final List<Map<String, Object?>> webSockets = [];
  final Map<String, Map<String, Object?>> _byId = {};
  final Map<String, Map<String, Object?>> _wsById = {};
  static const _maxEntries = 1000;

  void add(Map<String, Object?> event) {
    if (event['type'] == 'websocket') {
      _addWebSocket(event);
      return;
    }

    final id = event['id']?.toString();
    if (id == null || id.isEmpty) return;

    if (event['type'] == 'request') {
      final entry = <String, Object?>{
        'id': id,
        'request': event,
        'response': null,
        'error': null,
        'createdAt': event['timestamp'],
      };
      _byId[id] = entry;
      entries.insert(0, entry);
      if (entries.length > _maxEntries) {
        final removed = entries.removeLast();
        _byId.remove(removed['id']);
      }
      return;
    }

    final entry = _byId[id];
    if (entry == null) return;
    if (event['type'] == 'response') entry['response'] = event;
    if (event['type'] == 'error') entry['error'] = event;
  }

  void _addWebSocket(Map<String, Object?> event) {
    final id = event['id']?.toString();
    if (id == null || id.isEmpty) return;
    final socket = _wsById.putIfAbsent(id, () {
      final item = <String, Object?>{
        'id': id,
        'connect': event,
        'frames': <Map<String, Object?>>[],
        'closed': null,
      };
      webSockets.insert(0, item);
      return item;
    });
    if (event['event'] == 'frame') {
      (socket['frames'] as List<Map<String, Object?>>).insert(0, event);
    }
    if (event['event'] == 'close') socket['closed'] = event;
  }

  void clear() {
    entries.clear();
    webSockets.clear();
    _byId.clear();
    _wsById.clear();
  }
}

const _indexHtml = r'''
<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Flutter Network Inspector</title>
  <style>
    :root { color-scheme: light dark; --border:#d9dce1; --bg:#f6f7f9; --panel:#fff; --text:#202124; --muted:#5f6368; --accent:#1a73e8; --error:#c5221f; --ok:#188038; }
    @media (prefers-color-scheme: dark) { :root { --border:#3c4043; --bg:#202124; --panel:#292a2d; --text:#e8eaed; --muted:#9aa0a6; --accent:#8ab4f8; --error:#f28b82; --ok:#81c995; } }
    * { box-sizing: border-box; }
    body { margin:0; font:12px -apple-system,BlinkMacSystemFont,Segoe UI,sans-serif; background:var(--bg); color:var(--text); }
    .toolbar { height:42px; display:flex; gap:8px; align-items:center; padding:6px 10px; border-bottom:1px solid var(--border); background:var(--panel); }
    .toolbar input,.toolbar select { height:28px; border:1px solid var(--border); border-radius:4px; background:transparent; color:var(--text); padding:0 8px; }
    .toolbar input { width:280px; }
    button { height:28px; border:1px solid var(--border); border-radius:4px; background:transparent; color:var(--text); padding:0 10px; cursor:pointer; }
    button:hover { border-color:var(--accent); }
    .layout { display:grid; grid-template-rows:minmax(220px, 48vh) 1fr; height:calc(100vh - 42px); }
    table { width:100%; border-collapse:collapse; table-layout:fixed; background:var(--panel); }
    th,td { border-bottom:1px solid var(--border); padding:5px 8px; overflow:hidden; text-overflow:ellipsis; white-space:nowrap; text-align:left; }
    th { position:sticky; top:0; background:var(--panel); z-index:1; color:var(--muted); font-weight:500; }
    tr { cursor:pointer; }
    tr:hover, tr.selected { background:color-mix(in srgb, var(--accent) 12%, transparent); }
    .status.ok { color:var(--ok); }
    .status.err { color:var(--error); }
    .method { font-weight:600; }
    .main { overflow:auto; border-bottom:1px solid var(--border); }
    .detail { display:grid; grid-template-rows:36px 1fr; min-height:0; background:var(--panel); }
    .tabs { display:flex; gap:4px; align-items:end; padding:6px 10px 0; border-bottom:1px solid var(--border); }
    .tab { border-bottom:2px solid transparent; padding:8px 10px; cursor:pointer; color:var(--muted); }
    .tab.active { color:var(--accent); border-color:var(--accent); }
    pre { margin:0; padding:12px; overflow:auto; height:100%; white-space:pre-wrap; word-break:break-word; font:12px ui-monospace,SFMono-Regular,Menlo,monospace; }
    .empty { display:flex; height:100%; align-items:center; justify-content:center; color:var(--muted); }
    .pill { border:1px solid var(--border); border-radius:999px; padding:2px 7px; color:var(--muted); }
  </style>
</head>
<body>
  <div class="toolbar">
    <strong>Network</strong>
    <span class="pill" id="count">0</span>
    <input id="search" placeholder="Filter URL, domain, method, status">
    <select id="type"><option value="">All</option><option value="xhr">HTTP</option><option value="ws">WebSocket</option></select>
    <button id="copyCurl">Copy cURL</button>
    <button id="copyResponseBody">Copy response</button>
    <button id="clear">Clear</button>
  </div>
  <div class="layout">
    <div class="main">
      <table>
        <thead><tr><th style="width:72px">Method</th><th style="width:72px">Status</th><th>Name</th><th style="width:180px">Domain</th><th style="width:80px">Type</th><th style="width:90px">Time</th><th style="width:90px">Size</th></tr></thead>
        <tbody id="rows"></tbody>
      </table>
    </div>
    <div class="detail">
      <div class="tabs" id="tabs"></div>
      <div id="detailBody" class="empty">Select a request</div>
    </div>
  </div>
<script>
let entries = [];
let sockets = [];
let selectedId = null;
let selectedKind = 'http';
let activeTab = 'Headers';
const tabs = ['Headers', 'Payload', 'Preview', 'Response', 'Timing', 'Frames'];

async function load() {
  const res = await fetch('/api/entries');
  const data = await res.json();
  entries = data.entries || [];
  sockets = data.websockets || [];
  render();
}

function render() {
  const q = document.getElementById('search').value.toLowerCase();
  const type = document.getElementById('type').value;
  const rows = [];
  for (const e of entries) {
    const r = e.request || {};
    const s = e.response || e.error || {};
    const u = safeUrl(r.url);
    const status = s.status || (e.error ? 'ERR' : '...');
    rows.push({ kind:'http', id:e.id, method:r.method, status, name:u.pathname + u.search, domain:u.host, type:'xhr', duration:s.durationMs, size:s.size, raw:e });
  }
  for (const ws of sockets) {
    const c = ws.connect || {};
    const u = safeUrl(c.url);
    rows.push({ kind:'ws', id:ws.id, method:'WS', status:ws.closed ? 'closed' : 'open', name:u.pathname + u.search, domain:u.host, type:'ws', duration:'', size:(ws.frames || []).length + ' frames', raw:ws });
  }
  const filtered = rows.filter(row => (!type || row.type === type) && JSON.stringify(row).toLowerCase().includes(q));
  document.getElementById('count').textContent = filtered.length;
  document.getElementById('rows').innerHTML = filtered.map(row => `
    <tr class="${row.id === selectedId ? 'selected' : ''}" onclick="selectRow('${row.kind}','${row.id}')">
      <td class="method">${esc(row.method || '')}</td>
      <td class="status ${String(row.status).startsWith('2') ? 'ok' : (row.status === 'ERR' ? 'err' : '')}">${esc(row.status)}</td>
      <td>${esc(row.name)}</td>
      <td>${esc(row.domain)}</td>
      <td>${esc(row.type)}</td>
      <td>${row.duration == null ? '' : esc(row.duration + ' ms')}</td>
      <td>${esc(row.size ?? '')}</td>
    </tr>`).join('');
  renderDetail();
}

function selectRow(kind, id) {
  selectedKind = kind;
  selectedId = id;
  if (kind === 'ws') activeTab = 'Frames';
  render();
}

function selected() {
  return selectedKind === 'ws' ? sockets.find(x => x.id === selectedId) : entries.find(x => x.id === selectedId);
}

function renderDetail() {
  const item = selected();
  if (!item) {
    document.getElementById('tabs').innerHTML = '';
    document.getElementById('detailBody').className = 'empty';
    document.getElementById('detailBody').textContent = 'Select a request';
    return;
  }
  document.getElementById('tabs').innerHTML = tabs.map(t => `<div class="tab ${activeTab === t ? 'active' : ''}" onclick="activeTab='${t}';renderDetail()">${t}</div>`).join('');
  document.getElementById('detailBody').className = '';
  document.getElementById('detailBody').innerHTML = `<pre>${esc(contentFor(item, activeTab))}</pre>`;
}

function contentFor(item, tab) {
  if (selectedKind === 'ws') {
    if (tab !== 'Frames') return pretty(item.connect || {});
    return pretty(item.frames || []);
  }
  const req = item.request || {};
  const res = item.response || {};
  const err = item.error || null;
  if (tab === 'Headers') return pretty({ request: { method:req.method, url:req.url, headers:req.headers }, response: { status:res.status, headers:res.headers }, error:err });
  if (tab === 'Payload') return pretty({ query:req.query, body:req.body });
  if (tab === 'Preview') return previewText((res.body || {}).text);
  if (tab === 'Response') return pretty(res.body || (err || {}).body || {});
  if (tab === 'Timing') return pretty({ startedAt:req.timestamp, completedAt:(res.timestamp || (err || {}).timestamp), durationMs:(res.durationMs || (err || {}).durationMs) });
  return '';
}

function safeUrl(value) { try { return new URL(value); } catch (_) { return new URL('http://invalid/'); } }
function previewText(text) { try { return JSON.stringify(JSON.parse(text), null, 2); } catch (_) { return text || ''; } }
function pretty(value) { return JSON.stringify(value, null, 2); }
function esc(value) { return String(value ?? '').replace(/[&<>"']/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c])); }

function curlFor(item) {
  if (!item || selectedKind !== 'http') return '';
  const r = item.request || {};
  let cmd = `curl -X ${r.method || 'GET'} '${r.url || ''}'`;
  for (const [k,v] of Object.entries(r.headers || {})) cmd += ` \\\n  -H '${k}: ${v}'`;
  const body = (r.body || {}).text;
  if (body) cmd += ` \\\n  --data '${String(body).replaceAll("'", "'\\''")}'`;
  return cmd;
}

document.getElementById('search').oninput = render;
document.getElementById('type').onchange = render;
document.getElementById('clear').onclick = async () => { await fetch('/api/clear', {method:'POST'}); selectedId = null; await load(); };
document.getElementById('copyCurl').onclick = async () => navigator.clipboard.writeText(curlFor(selected()) || '');
document.getElementById('copyResponseBody').onclick = async () => {
  const item = selected();
  const body = selectedKind === 'http' ? (((item || {}).response || {}).body || {}).text : JSON.stringify(((item || {}).frames || []), null, 2);
  await navigator.clipboard.writeText(body || '');
};
setInterval(load, 800);
load();
</script>
</body>
</html>
''';
