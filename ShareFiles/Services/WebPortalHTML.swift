import Foundation

enum WebPortalHTML {
    static let page: String = #"""
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>ShareFiles — iPhone Local Transfer</title>
  <style>
    :root {
      --bg: #0b1120;
      --surface: #131c31;
      --surface-2: #1c2842;
      --border: #2a3958;
      --text: #f1f5f9;
      --muted: #94a3b8;
      --accent: #38bdf8;
      --accent-hover: #0ea5e9;
      --accent-soft: rgba(56, 189, 248, 0.14);
      --success: #22c55e;
      --warn: #f59e0b;
      --danger: #ef4444;
    }
    @media (prefers-color-scheme: light) {
      :root:not([data-theme="dark"]) {
        --bg: #f4f6fb;
        --surface: #ffffff;
        --surface-2: #eef2f9;
        --border: #d7e0ef;
        --text: #0f172a;
        --muted: #64748b;
        --accent: #0284c7;
        --accent-hover: #0369a1;
        --accent-soft: rgba(2, 132, 199, 0.12);
      }
    }
    :root[data-theme="light"] {
      --bg: #f4f6fb;
      --surface: #ffffff;
      --surface-2: #eef2f9;
      --border: #d7e0ef;
      --text: #0f172a;
      --muted: #64748b;
      --accent: #0284c7;
      --accent-hover: #0369a1;
      --accent-soft: rgba(2, 132, 199, 0.12);
    }
    * { box-sizing: border-box; font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif; }
    body { margin: 0; background: var(--bg); color: var(--text); padding: 18px 18px 96px; }
    .container { max-width: 1120px; margin: 0 auto; display: flex; flex-direction: column; gap: 16px; }
    header { display: flex; justify-content: space-between; align-items: center; flex-wrap: wrap; gap: 10px; }
    .brand { display: flex; align-items: center; gap: 10px; }
    .brand h1 { margin: 0; font-size: 1.35rem; letter-spacing: -0.02em; }
    .pill { font-size: 0.78rem; font-weight: 600; color: var(--accent); background: var(--accent-soft); padding: 4px 10px; border-radius: 999px; }
    .pill-muted { color: var(--muted); background: var(--surface-2); }
    .header-right { display: flex; align-items: center; gap: 8px; flex-wrap: wrap; }
    .tabs { display: flex; gap: 6px; flex-wrap: wrap; background: var(--surface); border: 1px solid var(--border); padding: 6px; border-radius: 14px; }
    .tab-btn {
      border: none; background: transparent; color: var(--muted); font-weight: 600; font-size: 0.9rem;
      padding: 8px 14px; border-radius: 10px; cursor: pointer; transition: 0.15s;
    }
    .tab-btn.active { background: var(--accent); color: #ffffff; }
    .tab-btn.hidden { display: none; }
    .panel { display: none; flex-direction: column; gap: 14px; }
    .panel.active { display: flex; }
    .card { background: var(--surface); border: 1px solid var(--border); border-radius: 16px; padding: 16px; }
    h2 { margin: 0 0 10px; font-size: 1.05rem; }
    .toolbar { display: flex; flex-wrap: wrap; gap: 10px; align-items: center; justify-content: space-between; }
    .toolbar-group { display: flex; flex-wrap: wrap; gap: 8px; align-items: center; }
    select, input[type="text"], textarea {
      background: var(--surface-2); color: var(--text); border: 1px solid var(--border);
      border-radius: 10px; padding: 8px 10px; font-size: 0.88rem;
    }
    .btn {
      background: var(--accent); color: #ffffff; border: none; border-radius: 10px;
      padding: 8px 14px; font-weight: 600; font-size: 0.88rem; cursor: pointer; text-decoration: none;
      display: inline-flex; align-items: center; gap: 6px; transition: 0.15s;
    }
    .btn:hover { background: var(--accent-hover); }
    .btn:disabled { opacity: 0.5; cursor: not-allowed; }
    .btn-ghost { background: var(--surface-2); color: var(--text); border: 1px solid var(--border); }
    .btn-ghost:hover { border-color: var(--accent); background: var(--surface-2); }
    .btn-danger { background: var(--danger); color: #fff; }
    .filter-pills { display: flex; gap: 6px; flex-wrap: wrap; }
    .chip {
      border: 1px solid var(--border); background: var(--surface-2); color: var(--muted);
      padding: 6px 12px; border-radius: 999px; font-size: 0.82rem; font-weight: 600; cursor: pointer;
    }
    .chip.active { background: var(--accent-soft); color: var(--accent); border-color: var(--accent); }
    .photo-grid {
      display: grid; grid-template-columns: repeat(auto-fill, minmax(150px, 1fr)); gap: 10px;
    }
    .photo-card {
      position: relative; aspect-ratio: 1 / 1; border-radius: 12px; overflow: hidden;
      background: var(--surface-2); border: 2px solid transparent; cursor: pointer; user-select: none;
    }
    .photo-card.selected { border-color: var(--accent); }
    .photo-card img { width: 100%; height: 100%; object-fit: cover; display: block; }
    .photo-check {
      position: absolute; top: 8px; left: 8px; width: 24px; height: 24px; border-radius: 999px;
      background: rgba(15, 23, 42, 0.72); border: 2px solid #fff; color: #fff;
      display: flex; align-items: center; justify-content: center; font-size: 0.78rem; font-weight: 700;
    }
    .photo-card.selected .photo-check { background: var(--accent); border-color: var(--accent); }
    .photo-badges {
      position: absolute; bottom: 6px; left: 6px; right: 6px; display: flex; justify-content: space-between;
      align-items: center; gap: 4px; pointer-events: none;
    }
    .mini-badge {
      background: rgba(15, 23, 42, 0.78); color: #f8fafc; font-size: 0.7rem; font-weight: 600;
      padding: 2px 6px; border-radius: 6px;
    }
    .mini-badge.done { background: rgba(34, 197, 94, 0.88); }
    .dropzone {
      border: 2px dashed var(--border); border-radius: 14px; padding: 30px 16px; text-align: center;
      cursor: pointer; transition: 0.2s;
    }
    .dropzone.dragover { border-color: var(--accent); background: var(--accent-soft); }
    .row { display: flex; align-items: center; justify-content: space-between; gap: 12px; padding: 10px 0; border-bottom: 1px solid var(--border); }
    .row:last-child { border-bottom: none; }
    .fname { font-weight: 600; word-break: break-all; }
    .fmeta { font-size: 0.82rem; color: var(--muted); }
    .progress-box { background: var(--surface-2); border: 1px solid var(--border); border-radius: 12px; padding: 14px; display: none; }
    .bar-bg { width: 100%; height: 10px; background: var(--bg); border-radius: 999px; overflow: hidden; margin: 8px 0; }
    .bar-fill { width: 0%; height: 100%; background: var(--success); transition: width 0.15s; }
    .floating-bar {
      position: fixed; left: 50%; bottom: 18px; transform: translateX(-50%);
      background: var(--surface); border: 1px solid var(--accent); box-shadow: 0 10px 30px rgba(0,0,0,0.35);
      border-radius: 999px; padding: 10px 16px; display: none; align-items: center; gap: 12px; z-index: 30;
      max-width: calc(100vw - 24px); flex-wrap: wrap; justify-content: center;
    }
    .modal {
      position: fixed; inset: 0; background: rgba(11, 17, 32, 0.9); display: none;
      align-items: center; justify-content: center; padding: 20px; z-index: 50;
    }
    .modal-box {
      background: var(--surface); border: 1px solid var(--border); border-radius: 16px;
      padding: 22px; width: 100%; max-width: 360px; text-align: center;
    }
    .pin-input {
      width: 100%; padding: 12px; font-size: 1.4rem; text-align: center; letter-spacing: 0.4em;
      border-radius: 10px; border: 1px solid var(--border); background: var(--surface-2); color: var(--text); margin: 14px 0;
    }
    .lightbox-box {
      max-width: 92vw; max-height: 90vh; background: var(--surface); border: 1px solid var(--border);
      border-radius: 16px; padding: 14px; display: flex; flex-direction: column; gap: 10px; align-items: center;
    }
    .lightbox-media { max-width: 85vw; max-height: 70vh; border-radius: 10px; background: #000; }
    .err { color: var(--danger); font-size: 0.84rem; min-height: 1.2em; }
    .beam-area { width: 100%; min-height: 160px; resize: vertical; line-height: 1.45; }
  </style>
</head>
<body>
  <div id="pinModal" class="modal">
    <div class="modal-box">
      <h2>Enter Session PIN</h2>
      <p class="fmeta">Use Laptop PIN for full Photos access, or Friend PIN for send/receive.</p>
      <input id="pinInput" class="pin-input" type="tel" maxlength="4" placeholder="••••" />
      <div id="pinErr" class="err"></div>
      <button class="btn" style="width:100%;justify-content:center;" onclick="submitPin()">Unlock</button>
    </div>
  </div>

  <div id="lightbox" class="modal" onclick="if(event.target===this) closeLightbox()">
    <div class="lightbox-box">
      <div id="lightboxContent"></div>
      <div class="toolbar" style="width:100%;">
        <span id="lightboxMeta" class="fmeta"></span>
        <div class="toolbar-group">
          <a id="lightboxDownload" class="btn" href="#">Download</a>
          <button class="btn btn-ghost" onclick="closeLightbox()">Close</button>
        </div>
      </div>
    </div>
  </div>

  <div class="container">
    <header>
      <div class="brand">
        <h1>ShareFiles</h1>
        <span id="modeBadge" class="pill">Connecting...</span>
        <span id="diskBadge" class="pill pill-muted" style="display:none;"></span>
      </div>
      <div class="header-right">
        <button class="btn btn-ghost" onclick="toggleTheme()">Theme</button>
        <button class="btn btn-ghost" onclick="refreshCurrentTab()">Refresh</button>
      </div>
    </header>

    <nav class="tabs">
      <button id="tabBtnPhotos" class="tab-btn active" onclick="switchTab('photos')">Photos Library</button>
      <button id="tabBtnShared" class="tab-btn" onclick="switchTab('shared')">Shared Queue</button>
      <button id="tabBtnUpload" class="tab-btn" onclick="switchTab('upload')">Send to iPhone</button>
      <button id="tabBtnBeam" class="tab-btn" onclick="switchTab('beam')">Text Beam</button>
    </nav>

    <!-- PHOTOS LIBRARY TAB (LAPTOP ONLY) -->
    <section id="panel-photos" class="panel active">
      <div id="photoAuthWarn" class="card" style="display:none;">
        <h2>Photos Access Required on iPhone</h2>
        <p class="fmeta">Tap <strong>Grant Full Photos Access</strong> inside the ShareFiles app on your iPhone, then click Refresh.</p>
      </div>

      <div class="card" style="display:flex;flex-direction:column;gap:12px;">
        <div class="toolbar">
          <div class="toolbar-group">
            <select id="albumSelect" onchange="resetAndLoadPhotos()"></select>
            <div class="filter-pills">
              <button class="chip active" data-type="all" onclick="setMediaFilter('all', this)">All</button>
              <button class="chip" data-type="image" onclick="setMediaFilter('image', this)">Photos</button>
              <button class="chip" data-type="video" onclick="setMediaFilter('video', this)">Videos</button>
              <button class="chip" data-type="favorites" onclick="setMediaFilter('favorites', this)">Favorites</button>
              <button class="chip" data-type="screenshots" onclick="setMediaFilter('screenshots', this)">Screenshots</button>
            </div>
          </div>
          <div class="toolbar-group">
            <button class="btn" onclick="startBatchImport(false)">Import All to Folder</button>
            <button class="btn btn-ghost" onclick="startBatchImport(true)">Import New Only</button>
          </div>
        </div>

        <div class="toolbar" style="border-top:1px solid var(--border);padding-top:10px;">
          <div class="toolbar-group">
            <label class="fmeta">Format:</label>
            <select id="formatSelect">
              <option value="original">Original (HEIC / MOV)</option>
              <option value="compatible">Compatible (JPEG / MP4)</option>
            </select>

            <label class="fmeta">Folders:</label>
            <select id="folderLayoutSelect">
              <option value="date">YYYY / MM Subfolders</option>
              <option value="flat">Flat Folder</option>
            </select>

            <label class="fmeta">Speed:</label>
            <select id="speedSelect">
              <option value="2">Safe (2 parallel)</option>
              <option value="4">Fast (4 parallel)</option>
            </select>
          </div>
          <span id="photoCountLabel" class="fmeta">0 items</span>
        </div>

        <div id="importProgressBox" class="progress-box">
          <div class="toolbar">
            <strong id="importStatusTitle">Importing...</strong>
            <div class="toolbar-group">
              <button id="pauseBtn" class="btn btn-ghost" onclick="togglePauseImport()">Pause</button>
              <button class="btn btn-danger" onclick="cancelImport()">Cancel</button>
            </div>
          </div>
          <div class="bar-bg"><div id="importBarFill" class="bar-fill"></div></div>
          <div id="importStatusMeta" class="fmeta">Starting...</div>
        </div>
      </div>

      <div id="photoGrid" class="photo-grid"></div>
      <div style="text-align:center;">
        <button id="loadMoreBtn" class="btn btn-ghost" style="display:none;" onclick="loadMorePhotos()">Load More</button>
      </div>
    </section>

    <!-- SHARED QUEUE TAB -->
    <section id="panel-shared" class="panel">
      <div class="card">
        <h2>Available from iPhone</h2>
        <div id="fileList"><p class="fmeta">Loading...</p></div>
      </div>
    </section>

    <!-- SEND TO IPHONE TAB -->
    <section id="panel-upload" class="panel">
      <div class="card">
        <h2>Send Files to iPhone</h2>
        <div id="dropzone" class="dropzone" onclick="document.getElementById('fileInput').click()">
          <p style="font-weight:600;margin-top:0;">Tap to pick or drag &amp; drop files here</p>
          <p class="fmeta">Photos, videos, PDFs, or any document — original quality</p>
          <input id="fileInput" type="file" multiple style="display:none" />
        </div>
        <div id="uploadProgressBox" class="progress-box" style="margin-top:12px;">
          <div id="uploadProgressText" class="fmeta">Uploading...</div>
          <div class="bar-bg"><div id="uploadBarFill" class="bar-fill"></div></div>
        </div>
      </div>
    </section>

    <!-- TEXT BEAM TAB (LAPTOP ONLY) -->
    <section id="panel-beam" class="panel">
      <div class="card" style="display:flex;flex-direction:column;gap:12px;">
        <h2>Text &amp; Link Beam</h2>
        <p class="fmeta" style="margin:0;">Instantly send links, commands, or notes between your laptop and iPhone clipboard.</p>
        <textarea id="beamText" class="beam-area" placeholder="Paste a link or note here..."></textarea>
        <div class="toolbar-group">
          <button class="btn" onclick="pushClipboard()">Send to iPhone Clipboard</button>
          <button class="btn btn-ghost" onclick="pullClipboard()">Pull from iPhone</button>
          <button class="btn btn-ghost" onclick="copyBeamText()">Copy Here</button>
          <span id="beamStatus" class="fmeta"></span>
        </div>
      </div>
    </section>
  </div>

  <div id="floatingBar" class="floating-bar">
    <span id="selectedSummary" style="font-weight:600;font-size:0.9rem;">0 selected</span>
    <button class="btn" onclick="importSelectedToFolder()">Import Selected to Folder</button>
    <button class="btn btn-ghost" onclick="downloadSelectedDirect()">Download</button>
    <button class="btn btn-ghost" onclick="clearSelection()">Clear</button>
  </div>

  <script>
    let sessionPin = sessionStorage.getItem('sf_pin') || '';
    let accessLevel = 'none';
    let currentTab = 'photos';
    let currentFilter = 'all';
    let loadedPhotos = [];
    let totalPhotos = 0;
    let photoOffset = 0;
    const PAGE_SIZE = 60;
    let selectedIds = new Set();
    let lastClickedIndex = -1;
    let importedIds = new Set(JSON.parse(localStorage.getItem('sf_imported_ids') || '[]'));

    let importState = { running: false, paused: false, cancelled: false };

    function toggleTheme() {
      const root = document.documentElement;
      const cur = root.getAttribute('data-theme');
      const next = cur === 'light' ? 'dark' : 'light';
      root.setAttribute('data-theme', next);
      localStorage.setItem('sf_theme', next);
    }
    const savedTheme = localStorage.getItem('sf_theme');
    if (savedTheme) document.documentElement.setAttribute('data-theme', savedTheme);

    function apiHeaders() {
      return { 'X-Pin': sessionPin };
    }

    async function init() {
      const res = await fetch('/api/status', { headers: apiHeaders() });
      if (res.status === 401) {
        document.getElementById('pinModal').style.display = 'flex';
        document.getElementById('pinInput').focus();
        return;
      }
      document.getElementById('pinModal').style.display = 'none';
      const status = await res.json();
      accessLevel = status.accessLevel || 'friend';

      const isLocal = location.hostname === 'localhost' || location.hostname === '127.0.0.1';
      const connLabel = isLocal ? 'USB Cable' : (location.hostname.startsWith('172.20.') ? 'USB / Hotspot' : 'Wi-Fi');
      document.getElementById('modeBadge').textContent =
        (accessLevel === 'laptop' ? 'Laptop · ' : 'Friend · ') + connLabel;

      if (status.freeDiskFormatted) {
        const db = document.getElementById('diskBadge');
        db.textContent = status.freeDiskFormatted + ' free on iPhone';
        db.style.display = 'inline-block';
      }

      if (accessLevel !== 'laptop') {
        document.getElementById('tabBtnPhotos').classList.add('hidden');
        document.getElementById('tabBtnBeam').classList.add('hidden');
        switchTab('shared');
      } else {
        document.getElementById('tabBtnPhotos').classList.remove('hidden');
        document.getElementById('tabBtnBeam').classList.remove('hidden');
        if (!status.photoLibraryAuthorized) {
          document.getElementById('photoAuthWarn').style.display = 'block';
        } else {
          document.getElementById('photoAuthWarn').style.display = 'none';
          await loadAlbums();
          await resetAndLoadPhotos();
        }
      }
      loadSharedFiles();
    }

    async function submitPin() {
      const val = document.getElementById('pinInput').value.trim();
      const res = await fetch('/api/verify-pin', { method: 'POST', headers: { 'X-Pin': val } });
      if (res.ok) {
        sessionPin = val;
        sessionStorage.setItem('sf_pin', val);
        document.getElementById('pinErr').textContent = '';
        init();
      } else {
        document.getElementById('pinErr').textContent = 'Incorrect PIN. Check your iPhone screen.';
      }
    }
    document.getElementById('pinInput').addEventListener('keydown', e => { if (e.key === 'Enter') submitPin(); });

    function switchTab(tab) {
      currentTab = tab;
      document.querySelectorAll('.tab-btn').forEach(b => b.classList.remove('active'));
      document.querySelectorAll('.panel').forEach(p => p.classList.remove('active'));
      const map = { photos: 'tabBtnPhotos', shared: 'tabBtnShared', upload: 'tabBtnUpload', beam: 'tabBtnBeam' };
      document.getElementById(map[tab]).classList.add('active');
      document.getElementById('panel-' + tab).classList.add('active');
      if (tab === 'shared') loadSharedFiles();
      if (tab === 'beam') pullClipboard();
    }

    function refreshCurrentTab() {
      if (currentTab === 'photos') init();
      else if (currentTab === 'shared') loadSharedFiles();
      else if (currentTab === 'beam') pullClipboard();
    }

    // --- PHOTOS LIBRARY ---
    async function loadAlbums() {
      const res = await fetch('/api/albums', { headers: apiHeaders() });
      if (!res.ok) return;
      const albums = await res.json();
      const sel = document.getElementById('albumSelect');
      sel.innerHTML = albums.map(a => `<option value="${escapeHtml(a.id)}">${escapeHtml(a.title)} (${a.count})</option>`).join('');
    }

    function setMediaFilter(type, btn) {
      currentFilter = type;
      document.querySelectorAll('.filter-pills .chip').forEach(c => c.classList.remove('active'));
      btn.classList.add('active');
      resetAndLoadPhotos();
    }

    async function resetAndLoadPhotos() {
      loadedPhotos = [];
      photoOffset = 0;
      clearSelection();
      document.getElementById('photoGrid').innerHTML = '';
      await loadMorePhotos();
    }

    async function loadMorePhotos() {
      const album = document.getElementById('albumSelect').value || 'all';
      const url = `/api/photos?album=${encodeURIComponent(album)}&type=${encodeURIComponent(currentFilter)}&offset=${photoOffset}&limit=${PAGE_SIZE}`;
      const res = await fetch(url, { headers: apiHeaders() });
      if (!res.ok) return;
      const data = await res.json();
      totalPhotos = data.total;
      document.getElementById('photoCountLabel').textContent = `${totalPhotos} items`;

      const startIdx = loadedPhotos.length;
      loadedPhotos = loadedPhotos.concat(data.items);
      photoOffset += data.items.length;

      const grid = document.getElementById('photoGrid');
      const frag = document.createDocumentFragment();
      data.items.forEach((item, i) => {
        const idx = startIdx + i;
        const card = document.createElement('div');
        card.className = 'photo-card' + (selectedIds.has(item.id) ? ' selected' : '');
        card.dataset.id = item.id;
        card.dataset.index = idx;
        const thumbUrl = `/api/photos/thumb?id=${encodeURIComponent(item.id)}&size=320&pin=${encodeURIComponent(sessionPin)}`;
        const durBadge = item.mediaType === 'video' ? `<span class="mini-badge">${formatDuration(item.duration)}</span>` : '';
        const cloudBadge = item.isCloudOnly ? `<span class="mini-badge">iCloud</span>` : '';
        const doneBadge = importedIds.has(item.id) ? `<span class="mini-badge done">Saved</span>` : '';
        card.innerHTML = `
          <img src="${thumbUrl}" loading="lazy" alt="${escapeHtml(item.filename)}" />
          <div class="photo-check" onclick="toggleSelect(event, ${idx})">✓</div>
          <div class="photo-badges">
            <div>${durBadge} ${cloudBadge}</div>
            <div>${doneBadge}</div>
          </div>
        `;
        card.addEventListener('click', e => {
          if (e.target.classList.contains('photo-check')) return;
          if (e.shiftKey || selectedIds.size > 0) toggleSelect(e, idx);
          else openLightbox(item);
        });
        frag.appendChild(card);
      });
      grid.appendChild(frag);

      document.getElementById('loadMoreBtn').style.display = loadedPhotos.length < totalPhotos ? 'inline-flex' : 'none';
    }

    function toggleSelect(event, idx) {
      event.stopPropagation();
      const item = loadedPhotos[idx];
      if (!item) return;

      if (event.shiftKey && lastClickedIndex >= 0) {
        const [a, b] = [Math.min(lastClickedIndex, idx), Math.max(lastClickedIndex, idx)];
        for (let i = a; i <= b; i++) selectedIds.add(loadedPhotos[i].id);
      } else {
        if (selectedIds.has(item.id)) selectedIds.delete(item.id);
        else selectedIds.add(item.id);
      }
      lastClickedIndex = idx;
      syncSelectionUI();
    }

    function clearSelection() {
      selectedIds.clear();
      lastClickedIndex = -1;
      syncSelectionUI();
    }

    function syncSelectionUI() {
      document.querySelectorAll('.photo-card').forEach(el => {
        el.classList.toggle('selected', selectedIds.has(el.dataset.id));
      });
      const bar = document.getElementById('floatingBar');
      if (selectedIds.size === 0) {
        bar.style.display = 'none';
        return;
      }
      let bytes = 0;
      loadedPhotos.forEach(p => { if (selectedIds.has(p.id)) bytes += (p.size || 0); });
      document.getElementById('selectedSummary').textContent = `${selectedIds.size} selected (${formatBytes(bytes)})`;
      bar.style.display = 'flex';
    }

    function openLightbox(item) {
      const fmt = document.getElementById('formatSelect').value;
      const fileUrl = `/api/photos/file?id=${encodeURIComponent(item.id)}&format=${fmt}&pin=${encodeURIComponent(sessionPin)}`;
      const content = document.getElementById('lightboxContent');
      if (item.mediaType === 'video') {
        content.innerHTML = `<video class="lightbox-media" controls autoplay src="${fileUrl}"></video>`;
      } else {
        const previewUrl = `/api/photos/thumb?id=${encodeURIComponent(item.id)}&size=1280&pin=${encodeURIComponent(sessionPin)}`;
        content.innerHTML = `<img class="lightbox-media" src="${previewUrl}" alt="${escapeHtml(item.filename)}" />`;
      }
      document.getElementById('lightboxMeta').textContent = `${item.filename} · ${item.sizeFormatted}`;
      const dl = document.getElementById('lightboxDownload');
      dl.href = fileUrl;
      dl.download = item.filename;
      document.getElementById('lightbox').style.display = 'flex';
    }

    function closeLightbox() {
      document.getElementById('lightboxContent').innerHTML = '';
      document.getElementById('lightbox').style.display = 'none';
    }

    // --- DIRECT WINDOWS FOLDER IMPORT ---
    async function fetchAllMatchingItems() {
      const album = document.getElementById('albumSelect').value || 'all';
      let all = [];
      let offset = 0;
      while (true) {
        const url = `/api/photos?album=${encodeURIComponent(album)}&type=${encodeURIComponent(currentFilter)}&offset=${offset}&limit=200`;
        const res = await fetch(url, { headers: apiHeaders() });
        if (!res.ok) break;
        const data = await res.json();
        all = all.concat(data.items);
        offset += data.items.length;
        if (offset >= data.total || data.items.length === 0) break;
      }
      return all;
    }

    async function startBatchImport(newOnly) {
      if (!window.showDirectoryPicker) {
        alert('Direct folder import requires Chrome or Edge on your laptop.');
        return;
      }
      const dirHandle = await window.showDirectoryPicker({ mode: 'readwrite' });
      let items = await fetchAllMatchingItems();
      if (newOnly) items = items.filter(i => !importedIds.has(i.id));
      if (!items.length) {
        alert(newOnly ? 'Everything in this view is already imported!' : 'No items to import.');
        return;
      }
      await runFolderImport(dirHandle, items);
    }

    async function importSelectedToFolder() {
      if (!window.showDirectoryPicker) {
        alert('Direct folder import requires Chrome or Edge on your laptop.');
        return;
      }
      const items = loadedPhotos.filter(p => selectedIds.has(p.id));
      if (!items.length) return;
      const dirHandle = await window.showDirectoryPicker({ mode: 'readwrite' });
      await runFolderImport(dirHandle, items);
    }

    function downloadSelectedDirect() {
      const fmt = document.getElementById('formatSelect').value;
      const items = loadedPhotos.filter(p => selectedIds.has(p.id));
      items.forEach((item, idx) => {
        setTimeout(() => {
          const a = document.createElement('a');
          a.href = `/api/photos/file?id=${encodeURIComponent(item.id)}&format=${fmt}&pin=${encodeURIComponent(sessionPin)}`;
          a.download = item.filename;
          document.body.appendChild(a);
          a.click();
          a.remove();
        }, idx * 250);
      });
    }

    function togglePauseImport() {
      importState.paused = !importState.paused;
      document.getElementById('pauseBtn').textContent = importState.paused ? 'Resume' : 'Pause';
    }

    function cancelImport() {
      importState.cancelled = true;
      importState.paused = false;
    }

    async function runFolderImport(rootDir, items) {
      const fmt = document.getElementById('formatSelect').value;
      const layout = document.getElementById('folderLayoutSelect').value;
      const concurrency = parseInt(document.getElementById('speedSelect').value, 10) || 2;

      importState = { running: true, paused: false, cancelled: false };
      const box = document.getElementById('importProgressBox');
      const title = document.getElementById('importStatusTitle');
      const meta = document.getElementById('importStatusMeta');
      const fill = document.getElementById('importBarFill');
      document.getElementById('pauseBtn').textContent = 'Pause';
      box.style.display = 'block';

      let completed = 0;
      let skipped = 0;
      let failed = 0;
      let totalBytesTransferred = 0;
      const startedAt = Date.now();
      let cursor = 0;

      async function getTargetDir(item) {
        if (layout !== 'date') return rootDir;
        const yDir = await rootDir.getDirectoryHandle(String(item.year || 'Unknown'), { create: true });
        const mStr = String(item.month || 1).padStart(2, '0');
        return await yDir.getDirectoryHandle(mStr, { create: true });
      }

      async function worker() {
        while (cursor < items.length && !importState.cancelled) {
          while (importState.paused && !importState.cancelled) {
            await new Promise(r => setTimeout(r, 250));
          }
          if (importState.cancelled) break;
          const idx = cursor++;
          const item = items[idx];

          try {
            const targetDir = await getTargetDir(item);
            let outName = item.filename;
            if (fmt === 'compatible') {
              const lower = outName.toLowerCase();
              if (item.mediaType === 'image' && (lower.endsWith('.heic') || lower.endsWith('.heif'))) {
                outName = outName.replace(/\.[^.]+$/, '.jpg');
              } else if (item.mediaType === 'video' && !lower.endsWith('.mp4')) {
                outName = outName.replace(/\.[^.]+$/, '.mp4');
              }
            }

            // Skip if already exists on disk (instant resume support)
            let exists = false;
            try { await targetDir.getFileHandle(outName, { create: false }); exists = true; } catch (_) {}
            if (exists) {
              skipped++;
              importedIds.add(item.id);
              completed++;
              updateProgressUI(item.filename);
              continue;
            }

            const url = `/api/photos/file?id=${encodeURIComponent(item.id)}&format=${fmt}&pin=${encodeURIComponent(sessionPin)}`;
            const res = await fetch(url);
            if (!res.ok) throw new Error('HTTP ' + res.status);

            const fileHandle = await targetDir.getFileHandle(outName, { create: true });
            const writable = await fileHandle.createWritable();
            const reader = res.body.getReader();
            while (true) {
              const { done, value } = await reader.read();
              if (done) break;
              await writable.write(value);
              totalBytesTransferred += value.byteLength;
            }
            await writable.close();

            importedIds.add(item.id);
            completed++;
          } catch (e) {
            failed++;
            completed++;
          }
          updateProgressUI(item.filename);
        }
      }

      function updateProgressUI(currentName) {
        const pct = Math.round((completed / items.length) * 100);
        fill.style.width = pct + '%';
        const elapsedSec = Math.max(0.5, (Date.now() - startedAt) / 1000);
        const speedMB = (totalBytesTransferred / (1024 * 1024) / elapsedSec).toFixed(1);
        title.textContent = importState.cancelled
          ? `Cancelled (${completed}/${items.length})`
          : `Importing ${completed} / ${items.length} (${pct}%)`;
        meta.textContent = `${currentName} · ${speedMB} MB/s · Skipped: ${skipped} · Failed: ${failed}`;
      }

      await Promise.all(Array.from({ length: concurrency }, () => worker()));
      localStorage.setItem('sf_imported_ids', JSON.stringify(Array.from(importedIds)));
      importState.running = false;
      if (!importState.cancelled) {
        title.textContent = `Import Complete! (${completed - failed} saved, ${skipped} skipped, ${failed} failed)`;
        fill.style.width = '100%';
      }
    }

    // --- SHARED QUEUE ---
    async function loadSharedFiles() {
      const res = await fetch('/api/files', { headers: apiHeaders() });
      if (!res.ok) return;
      const files = await res.json();
      const list = document.getElementById('fileList');
      if (!files.length) {
        list.innerHTML = '<p class="fmeta">No files queued on iPhone yet. Pick files in the Share tab and tap Refresh.</p>';
        return;
      }
      list.innerHTML = files.map(f => `
        <div class="row">
          <div>
            <div class="fname">${escapeHtml(f.name)}</div>
            <div class="fmeta">${escapeHtml(f.sizeFormatted)}</div>
          </div>
          <a class="btn" href="/download/${encodeURIComponent(f.id)}?pin=${encodeURIComponent(sessionPin)}">Download</a>
        </div>
      `).join('');
    }

    // --- UPLOAD TO IPHONE ---
    const dropzone = document.getElementById('dropzone');
    const fileInput = document.getElementById('fileInput');
    dropzone.addEventListener('dragover', e => { e.preventDefault(); dropzone.classList.add('dragover'); });
    dropzone.addEventListener('dragleave', () => dropzone.classList.remove('dragover'));
    dropzone.addEventListener('drop', e => {
      e.preventDefault();
      dropzone.classList.remove('dragover');
      if (e.dataTransfer.files.length) uploadQueue(Array.from(e.dataTransfer.files));
    });
    fileInput.addEventListener('change', () => {
      if (fileInput.files.length) uploadQueue(Array.from(fileInput.files));
      fileInput.value = '';
    });

    async function uploadQueue(files) {
      const box = document.getElementById('uploadProgressBox');
      const text = document.getElementById('uploadProgressText');
      const fill = document.getElementById('uploadBarFill');
      box.style.display = 'block';
      for (let i = 0; i < files.length; i++) {
        const file = files[i];
        text.textContent = `Uploading (${i + 1}/${files.length}): ${file.name}`;
        fill.style.width = '0%';
        try {
          await uploadSingleFile(file, pct => { fill.style.width = pct + '%'; });
        } catch (err) {
          text.textContent = `Failed on ${file.name}: ${err.message}`;
          return;
        }
      }
      fill.style.width = '100%';
      text.textContent = `Sent ${files.length} file(s) to iPhone!`;
    }

    function uploadSingleFile(file, onProgress) {
      return new Promise((resolve, reject) => {
        const xhr = new XMLHttpRequest();
        const url = `/upload?name=${encodeURIComponent(file.name)}&pin=${encodeURIComponent(sessionPin)}`;
        xhr.open('POST', url, true);
        xhr.upload.onprogress = e => {
          if (e.lengthComputable) onProgress(Math.round((e.loaded / e.total) * 100));
        };
        xhr.onload = () => {
          if (xhr.status >= 200 && xhr.status < 300) resolve();
          else reject(new Error('HTTP ' + xhr.status));
        };
        xhr.onerror = () => reject(new Error('Network error'));
        xhr.send(file);
      });
    }

    // --- TEXT BEAM ---
    async function pullClipboard() {
      const res = await fetch('/api/clipboard', { headers: apiHeaders() });
      if (!res.ok) return;
      const data = await res.json();
      document.getElementById('beamText').value = data.text || '';
      document.getElementById('beamStatus').textContent = 'Pulled from iPhone';
    }

    async function pushClipboard() {
      const text = document.getElementById('beamText').value;
      const res = await fetch('/api/clipboard', {
        method: 'POST',
        headers: { 'X-Pin': sessionPin, 'Content-Type': 'text/plain; charset=utf-8' },
        body: text
      });
      document.getElementById('beamStatus').textContent = res.ok ? 'Sent to iPhone clipboard!' : 'Send failed';
    }

    async function copyBeamText() {
      await navigator.clipboard.writeText(document.getElementById('beamText').value);
      document.getElementById('beamStatus').textContent = 'Copied to laptop clipboard!';
    }

    function formatBytes(bytes) {
      if (!bytes) return '0 B';
      const units = ['B', 'KB', 'MB', 'GB'];
      let i = 0, val = bytes;
      while (val >= 1024 && i < units.length - 1) { val /= 1024; i++; }
      return val.toFixed(val >= 10 || i === 0 ? 0 : 1) + ' ' + units[i];
    }

    function formatDuration(sec) {
      const s = Math.round(sec || 0);
      const m = Math.floor(s / 60);
      const r = String(s % 60).padStart(2, '0');
      return `${m}:${r}`;
    }

    function escapeHtml(s) {
      return String(s).replace(/[&<>"']/g, c => ({ '&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;' }[c]));
    }

    init();
  </script>
</body>
</html>
"""#
}
