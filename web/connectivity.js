(() => {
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
