(() => {
  const key = 'resqsim.relayCode.v1';
  const relayCode = () => {
    try { return localStorage.getItem(key); } catch { return null; }
  };
  globalThis.resqRelaySetup = () => {
    const value = prompt('TURN · Enter the device access code. Leave blank to disable relay. Never enter an API token.');
    if (value === null) return;
    try {
      if (!value.trim()) localStorage.removeItem(key);
      else localStorage.setItem(key, value.trim());
    } catch { alert('Storage unavailable. Direct connection only.'); return; }
    if (value.trim()) {
      globalThis.resqCheckTurn().then(status => alert(status));
    }
  };
  globalThis.resqCheckTurn = async () => {
    let pc, timer;
    try {
      pc = new RTCPeerConnection({iceTransportPolicy:'relay'});
      const status = await globalThis.resqIce(pc);
      if (!pc.getConfiguration().iceServers?.length) return status;
      pc.createDataChannel('relay-check');
      const gathered = new Promise(resolve => {
        pc.onicecandidate = ({candidate}) => {
          if (!candidate) resolve(false);
          else if (candidate.type === 'relay' || candidate.candidate?.includes(' typ relay')) resolve(true);
        };
        timer = setTimeout(() => resolve(false), 6000);
      });
      await pc.setLocalDescription(await pc.createOffer());
      return await gathered ? 'TURN relay candidate available. Pair devices to test the link.'
        : 'Credentials accepted, but no TURN candidate. Check network access.';
    } catch { return 'Unable to check WebRTC relay access.'; }
    finally { clearTimeout(timer); pc?.close(); }
  };
  globalThis.resqIce = async pc => {
    const code = relayCode();
    if (!code) return 'Direct only · TURN not configured';
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), 3500);
    try {
      const res = await fetch('/.netlify/functions/turn', {
        method:'POST', cache:'no-store', signal:controller.signal, redirect:'error',
        headers:{ Authorization:'Bearer ' + code },
      });
      if (res.status === 403) return 'Direct only · TURN code rejected';
      if (!res.ok) return 'Direct only · TURN service unavailable';
      const {iceServers} = await res.json();
      if (!iceServers?.length) return 'Direct only · TURN unavailable';
      const config = pc.getConfiguration();
      pc.setConfiguration({...config, iceServers:[...(config.iceServers || []), ...iceServers]});
      return 'TURN credentials loaded · ICE selects route';
    } catch { return 'Direct only · TURN setup failed'; }
    finally { clearTimeout(timer); }
  };
  globalThis.resqRoute = async pc => {
    const stats = await pc.getStats();
    let selected, fallback;
    stats.forEach(s => {
      if (s.type === 'transport' && s.selectedCandidatePairId) selected = stats.get(s.selectedCandidatePairId);
      if (s.type === 'candidate-pair' && s.state === 'succeeded' && (s.selected || s.nominated)) {
        if (!fallback || s.selected) fallback = s;
      }
    });
    const pair = selected || fallback;
    if (!pair) return '';
    const types = [pair.localCandidateId,pair.remoteCandidateId].map(id=>stats.get(id)?.candidateType);
    const route = types.includes('relay') ? 'TURN' :
      types.every(t=>['host','srflx','prflx'].includes(t)) ? 'Direct' : '';
    const ms = pair.currentRoundTripTime;
    return [route, Number.isFinite(ms) && ms >= 0 ? Math.round(ms*1000)+' ms' : ''].filter(Boolean).join(' · ');
  };
})();
