// Camera frames are decoded locally. Never open links returned by the decoder.
window.resqQr = (() => {
  let active;
  const stop = () => active?.('');
  function matrix(value) {
    try {
      const qr = window.qrcode(0, 'M');
      qr.addData(value, 'Byte');
      qr.make();
      const n = qr.getModuleCount();
      return Array.from({length:n}, (_,y) =>
        Array.from({length:n}, (_,x) => qr.isDark(y,x) ? '1' : '0').join('')).join('\n');
    } catch { return null; }
  }
  function scan(cancel, title) {
    stop();
    return new Promise(resolve => {
      const dialog = document.createElement('dialog');
      const video = document.createElement('video');
      const button = document.createElement('button');
      const heading = document.createElement('div');
      const canvas = document.createElement('canvas');
      const ctx = canvas.getContext('2d', {willReadFrequently:true});
      let finished = false, stream, timer, deadline;
      function finish(result) {
        if (finished) return;
        finished = true;
        clearTimeout(timer);
        clearTimeout(deadline);
        stream?.getTracks().forEach(track => track.stop());
        video.srcObject = null;
        document.removeEventListener('visibilitychange', hidden);
        window.removeEventListener('pagehide', hidden);
        dialog.remove();
        active = null;
        resolve(result);
      }
      const hidden = () => finish('');
      active = finish;
      dialog.style.cssText = 'background:#111d2b;color:white;border:1px solid #34475c;border-radius:20px;padding:20px;font:18px system-ui;text-align:center';
      heading.textContent = title;
      video.muted = true;
      video.playsInline = true;
      video.style.cssText = 'display:block;margin:16px auto;width:min(78vw,62vh);aspect-ratio:1;object-fit:cover;background:black;border-radius:12px';
      button.textContent = cancel;
      button.style.cssText = 'font:18px system-ui;color:#fff;border-radius:10px;background:#1c2c3e;border:1px solid #34475c;padding:14px 40px';
      button.onclick = hidden;
      dialog.oncancel = hidden;
      dialog.append(heading,video,button);
      document.body.append(dialog);
      document.addEventListener('visibilitychange',hidden);
      window.addEventListener('pagehide',hidden);
      deadline = setTimeout(()=>finish('!camera'),90000);
      function frame() {
        if (finished) return;
        try {
          const size = Math.min(video.videoWidth,video.videoHeight);
          if (size && video.readyState >= 2) {
            const n = Math.min(size,800);
            if (canvas.width !== n || canvas.height !== n) canvas.width = canvas.height = n;
            ctx.drawImage(video,(video.videoWidth-size)/2,(video.videoHeight-size)/2,size,size,0,0,n,n);
            const result = window.jsQR(ctx.getImageData(0,0,n,n).data,n,n,{inversionAttempts:'dontInvert'});
            if (result?.data) return finish(result.data);
          }
          timer = setTimeout(frame,140);
        } catch { finish('!camera'); }
      }
      (async () => {
        try {
          dialog.showModal();
          stream = await navigator.mediaDevices.getUserMedia({video:{facingMode:{ideal:'environment'}},audio:false});
          if (finished) return stream.getTracks().forEach(track => track.stop());
          video.srcObject = stream;
          await video.play();
          frame();
        } catch { finish('!camera'); }
      })();
    });
  }
  return {matrix,scan,stop};
})();
