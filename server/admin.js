const crypto = require('crypto');
const fs = require('fs');
const path = require('path');
const serverStartedAt = new Date();
const logBuffer = require('./logBuffer');
const {
  verifyAdmin, getInquiries, getInquiryById, resolveInquiry,
  getReports, getReportGroup, updateReportGroupStatus,
  getUserReportsReceived, getUserReportSummary, getTopReportedUsers,
  getUsers, getAppVersionsInUse, getUserDetail, clearCustomTitle, setCustomTitleByAdmin,
  getSeasons, getSeasonRewardConfig, saveSeasonRewardConfig,
  clearSeasonRewardConfig, getSeasonRewardsGranted, getSeasonRewardAudit, SEASON_GAME_TYPES, listActiveProfilePhotos, getPhotoRejections, deletePhotoRejection, getAdminGoldHistory, getAdminPurchaseHistory, getAdminUserInventory, adminExtendUserItem, adminRevokeUserItem, getAdminDmPartners, getAdminDmThread, getShopItemHolderCounts, getShopPurchaseLog, getShopPurchaseLogSummary,
  getActiveUserSummary, getActiveUsersSeries, getRetentionCohorts, getVisitFrequency,
  getHourlyActivity, getStickyUsers, getAcquisitionBreakdown, getDailyActiveSince,
  isKstNight, getMarketingConfirmStats, getAllFcmTokenRows, markFcmTokensInvalid, getFcmTokenStats, getMarketingAudience, createPushCampaign, listPushCampaigns, getPushCampaign,
  reserveCampaignRecipients, openCampaignForClaims, recordCampaignSend, getCampaignRecipients,
  scheduleCampaign, cancelCampaignSchedule, claimCampaignForSend, failCampaignSend,
  listPushTemplates, getPushTemplate, createPushTemplate, updatePushTemplate, deletePushTemplate,
  deleteUser, getDashboardStats, getDashboardActivityTopPlayers, getAdminRecentMatches, setChatBan, setAdminMemo, resetPasswordByAdmin, getRecoveryRequests,
  getAppAssetManifestRows, deleteAppAsset, resolveRecoveryRequest, adminClearProfilePhoto, getRecentMatches, MATCH_HISTORY_MAX_DEPTH, adminAdjustGold, adminAdjustExp, setUserAdmin,
  getBankDeposits, countPendingBankDepositsAll, approveBankDeposit, rejectBankDeposit,
  getAttendanceDashboardStats, listAttendanceLog, getAttendanceBreakdown, getAttendanceForNickname,
  getDetailedAdminStats, getAdminNavBadges,
  getAllShopItemsAdmin, addShopItem, updateShopItem, deleteShopItem, getShopItemById,
  getAllGoldProductsAdmin, getGoldProductById, addGoldProduct, updateGoldProduct, deleteGoldProduct,
  getIapReceipts, getIapReceiptById, refundIapReceipt, autoRefundByTransaction,
  getIapAttempts, getIapAttemptById, getRefundIssues, listConsumptionRequests,
  getConfig, updateConfig,
  getNotices, getNoticeById, createNotice, updateNotice, deleteNotice,
  insertMaintenanceHistory, getMaintenanceHistory,
  getBroadcastFcmTokens, insertPushHistory, updatePushHistoryCounts, getPushHistory,
  getUnifiedPushHistory, getPushHistoryCounts, PUSH_LOG_RETENTION_DAYS,
  sendMail, listMail, getMailDetail, deleteMail, getMailPushTokens, insertPushRecipients, getPushHistoryDetail,
  upsertCoupon, getCouponByCode, listCoupons, getCouponRedemptions, deleteCoupon, normalizeCouponCode,
} = require('./db/database');
const { refundGoogleOrder } = require('./iap/GoogleVerify');
// 정보통신망법 §50 ④ — the "(광고)" label and the opt-out line. See
// marketing_rules.js.
const {
  MARKETING_OPT_OUT_LINE,
  withMarketingOptOut,
  adTitleLooksLabelled,
} = require('./marketing_rules');
// 발송 절차는 예약 틱과 공유한다 — push_campaign_send.js 의 머리말 참고.
const { sendCampaign } = require('./push_campaign_send');
const {
  PUSH_TEMPLATE_VARS,
  NICKNAME_PREVIEW_RE_SOURCE,
  previewPushTemplate,
  templateTextError,
  templateVarsUsed,
} = require('./push_template');
const minioClient = require('./storage/minioClient');
const {
  TITLE_COLORS: CUSTOM_TITLE_HEX,
  validateAdminTitle,
  ADMIN_MAX_LENGTH: TITLE_ADMIN_MAX,
} = require('./moderation/customTitle');
const fillerRooms = require('./lobby/fillerRooms');
const missions = require('./missions/missions');
const missionLabels = require('./missions/labels');
const { isPhotoKeyReported } = require('./db/database');

// In-memory session store: token -> { username, createdAt }
const sessions = new Map();
const SESSION_MAX_AGE = 24 * 60 * 60 * 1000; // 24 hours
const isProduction = process.env.NODE_ENV === 'production';

// Login brute-force guard: per-IP failed-attempt tracking with lockout.
const loginAttempts = new Map(); // ip -> { count, firstAt, lockedUntil }
const LOGIN_MAX_FAILS = 5;
const LOGIN_WINDOW_MS = 15 * 60 * 1000;  // fails within this window accumulate
const LOGIN_LOCK_MS = 15 * 60 * 1000;    // lock duration once threshold hit
function loginClientIp(req) {
  return String(req.headers['x-forwarded-for'] || '').split(',')[0].trim()
    || req.socket?.remoteAddress || 'unknown';
}

// Clean up expired sessions + stale login-attempt records every hour
setInterval(() => {
  const now = Date.now();
  for (const [token, session] of sessions) {
    if (now - session.createdAt > SESSION_MAX_AGE) {
      sessions.delete(token);
    }
  }
  for (const [ip, rec] of loginAttempts) {
    const active = (rec.lockedUntil && rec.lockedUntil > now)
      || (now - rec.firstAt < LOGIN_WINDOW_MS);
    if (!active) loginAttempts.delete(ip);
  }
}, 60 * 60 * 1000);

function getSessionFromCookie(req) {
  const cookie = req.headers.cookie || '';
  const match = cookie.match(/tc_admin_session=([^;]+)/);
  if (!match) return null;
  const token = match[1];
  const session = sessions.get(token);
  if (!session) return null;
  if (Date.now() - session.createdAt > SESSION_MAX_AGE) {
    sessions.delete(token);
    return null;
  }
  return { token, session };
}

function setSessionCookie(res, token) {
  const expires = new Date(Date.now() + SESSION_MAX_AGE).toUTCString();
  const flags = `HttpOnly; SameSite=Strict; Path=/tc-backstage; Max-Age=${Math.floor(SESSION_MAX_AGE / 1000)}; Expires=${expires}${isProduction ? '; Secure' : ''}`;
  res.setHeader('Set-Cookie', `tc_admin_session=${token}; ${flags}`);
}

function clearSessionCookie(res) {
  const flags = `HttpOnly; SameSite=Strict; Path=/tc-backstage; Max-Age=0${isProduction ? '; Secure' : ''}`;
  res.setHeader('Set-Cookie', `tc_admin_session=; ${flags}`);
}

function parseBody(req) {
  const MAX_BODY_SIZE = 1024 * 100; // 100KB
  return new Promise((resolve, reject) => {
    let body = '';
    req.on('data', chunk => {
      body += chunk;
      if (body.length > MAX_BODY_SIZE) {
        req.destroy();
        reject(new Error('Request body too large'));
        return;
      }
    });
    req.on('end', () => {
      const params = new URLSearchParams(body);
      const result = {};
      for (const [key, value] of params) {
        result[key] = value;
      }
      resolve(result);
    });
  });
}

function html(res, content, status = 200) {
  res.writeHead(status, { 'Content-Type': 'text/html; charset=utf-8' });
  res.end(content);
}

function json(res, payload, status = 200) {
  res.writeHead(status, { 'Content-Type': 'application/json; charset=utf-8' });
  res.end(JSON.stringify(payload));
}

function redirect(res, location) {
  res.writeHead(302, { Location: location });
  res.end();
}

// ===== Layout & Styles =====

const { saveAppImage, readImageUpload } = require('./app_assets');

// 모양(CSS·사이드바·아이콘)은 admin_theme.js 에 있다. 여기서는 사이드바 배지와 접속 현황 같은
// "페이지가 열릴 때의 값"만 모아서 넘긴다.
const { renderLayout, renderLoginPage, icon: themeIcon } = require('./admin_theme');

// 사이드바 배지(미처리 문의·신고·입금)는 모든 페이지가 쓰는데 layout() 은 동기 함수라서, 30초마다
// 갱신해 두는 값을 읽는다. 조회가 실패하면 직전 값을 그대로 둔다.
let navBadges = { inquiries: 0, reports: 0, deposits: 0 };
let navBadgesAt = 0;
let navBadgesLoading = false;
function refreshNavBadges() {
  if (navBadgesLoading || Date.now() - navBadgesAt < 30000) return;
  navBadgesLoading = true;
  getAdminNavBadges()
    .then((b) => { navBadges = b; navBadgesAt = Date.now(); })
    .catch(() => { navBadgesAt = Date.now() - 20000; })
    .finally(() => { navBadgesLoading = false; });
}
// 접속 현황은 대시보드 요청마다 갱신한다(wss 를 가진 쪽이 handleAdminRoute 라서).
let liveNow = null;

// pendingDeposits drives the badge on the 입금확인 tab. Passed in rather than
// queried here because layout() is synchronous and called from every page.
function layout(title, content, activePage = '', pendingDeposits = 0) {
  refreshNavBadges();
  return renderLayout({ title, content, activePage, pendingDeposits, badges: navBadges, live: liveNow });
}

function serverLogsPage() {
  const instance = process.env.INSTANCE_NAME || 'unknown';
  const content = `
  <div class="hero" style="margin-bottom:16px">
    <h1 style="margin:0">서버 로그 <span style="font-size:13px;font-weight:500;opacity:.7">(실시간)</span></h1>
    <div style="font-size:13px;opacity:.75;margin-top:8px;line-height:1.6">
      인스턴스 <b>${escapeHtml(instance)}</b> · 메모리 링버퍼 <b>최근 ${logBuffer.MAX_LINES}줄</b> · 재시작 시 초기화.
      블루/그린 배포 중에는 nginx가 현재 라우팅하는 인스턴스의 로그만 보입니다.
      전체 이력은 호스팅 플랫폼 로그(Render/docker logs)를 보세요.
    </div>
  </div>
  <div class="card" style="padding:14px">
    <div style="display:flex;flex-wrap:wrap;gap:10px;align-items:center;margin-bottom:10px">
      <span id="logConn" style="font-size:12px;padding:4px 10px;border-radius:999px;background:#fff3e0;color:#e65100">연결 중…</span>
      <label style="font-size:13px"><input type="checkbox" class="lvl" value="info" checked> info</label>
      <label style="font-size:13px"><input type="checkbox" class="lvl" value="warn" checked> warn</label>
      <label style="font-size:13px"><input type="checkbox" class="lvl" value="error" checked> error</label>
      <label style="font-size:13px"><input type="checkbox" class="lvl" value="debug" checked> debug</label>
      <input id="logFilter" type="text" placeholder="텍스트 필터…" style="flex:1;min-width:160px;padding:7px 10px;border:1px solid #ddd;border-radius:8px;font-size:13px">
      <button id="logPause" class="btn">일시정지</button>
      <label style="font-size:13px"><input type="checkbox" id="logAutoscroll" checked> 자동 스크롤</label>
      <button id="logClear" class="btn">지우기</button>
      <span id="logCount" style="font-size:12px;opacity:.6"></span>
    </div>
    <pre id="logView" style="margin:0;height:68vh;overflow:auto;background:#0d1117;color:#c9d1d9;padding:12px;border-radius:8px;font-size:12px;line-height:1.5;white-space:pre-wrap;word-break:break-word"></pre>
  </div>
  <script>
  (function(){
    var view=document.getElementById('logView');
    var conn=document.getElementById('logConn');
    var countEl=document.getElementById('logCount');
    var filterEl=document.getElementById('logFilter');
    var pauseBtn=document.getElementById('logPause');
    var autoscroll=document.getElementById('logAutoscroll');
    var MAX_DOM=4000;
    var paused=false, total=0;
    var COLOR={info:'#c9d1d9',warn:'#e3b341',error:'#f85149',debug:'#8b949e'};
    function levels(){
      var s={};
      document.querySelectorAll('.lvl').forEach(function(c){s[c.value]=c.checked;});
      return s;
    }
    function matches(el){
      var lv=levels();
      if(!lv[el.dataset.level]) return false;
      var f=filterEl.value.trim().toLowerCase();
      if(f && el.textContent.toLowerCase().indexOf(f)<0) return false;
      return true;
    }
    function relayout(){
      var shown=0;
      var rows=view.children;
      for(var i=0;i<rows.length;i++){
        var ok=matches(rows[i]);
        rows[i].style.display=ok?'':'none';
        if(ok) shown++;
      }
      countEl.textContent=shown+' / '+total+' 줄';
    }
    function pad(n){return n<10?'0'+n:''+n;}
    function append(e){
      total++;
      var d=new Date(e.ts);
      var ts=pad(d.getHours())+':'+pad(d.getMinutes())+':'+pad(d.getSeconds());
      var row=document.createElement('div');
      row.dataset.level=e.level;
      row.style.color=COLOR[e.level]||'#c9d1d9';
      var tag=document.createElement('span');
      tag.style.opacity='.55';
      tag.textContent=ts+' ['+e.level+'] ';
      row.appendChild(tag);
      row.appendChild(document.createTextNode(e.line));
      var ok=matches(row);
      row.style.display=ok?'':'none';
      view.appendChild(row);
      while(view.children.length>MAX_DOM) view.removeChild(view.firstChild);
      if(ok){
        var n=countEl.textContent;
        if(autoscroll.checked && !paused) view.scrollTop=view.scrollHeight;
      }
      // Cheap counter update without full relayout on every line.
      relayoutThrottled();
    }
    var relayoutPending=false;
    function relayoutThrottled(){
      if(relayoutPending) return;
      relayoutPending=true;
      requestAnimationFrame(function(){relayoutPending=false;relayout();});
    }
    var buffered=[];
    function flush(){
      if(!buffered.length) return;
      var b=buffered;buffered=[];
      b.forEach(append);
    }
    setInterval(function(){ if(!paused) flush(); },300);
    pauseBtn.onclick=function(){
      paused=!paused;
      pauseBtn.textContent=paused?'재개':'일시정지';
      pauseBtn.style.background=paused?'#e65100':'';
      pauseBtn.style.color=paused?'#fff':'';
      if(!paused) flush();
    };
    document.getElementById('logClear').onclick=function(){
      view.innerHTML='';total=0;relayout();
    };
    filterEl.oninput=relayout;
    document.querySelectorAll('.lvl').forEach(function(c){c.onchange=relayout;});
    var es;
    function connect(){
      es=new EventSource('/tc-backstage/logs/stream');
      es.onopen=function(){conn.textContent='● 연결됨';conn.style.background='#e8f5e9';conn.style.color='#2e7d32';};
      es.addEventListener('log',function(ev){
        try{ buffered.push(JSON.parse(ev.data)); }catch(_){}
      });
      es.onerror=function(){
        conn.textContent='● 재연결 중…';conn.style.background='#fff3e0';conn.style.color='#e65100';
        // EventSource auto-reconnects (sends Last-Event-ID); nothing to do.
      };
    }
    connect();
    window.addEventListener('beforeunload',function(){ if(es) es.close(); });
  })();
  </script>`;
  return layout('서버 로그', content, 'logs');
}

function loginPage(error = '') {
  return renderLoginPage(error);
}

function categoryBadge(cat) {
  const map = { bug: '버그', suggestion: '건의', payment: '결제·환불', other: '기타' };
  return `<span class="badge badge-${cat}">${map[cat] || cat}</span>`;
}

function statusBadge(status) {
  const statusMap = { pending: '대기', resolved: '처리됨', reviewed: '검토됨' };
  return `<span class="badge badge-${status}">${statusMap[status] || status}</span>`;
}

function deviceBadge(platform) {
  if (!platform) return '<span style="color:#ccc">-</span>';
  const p = platform.toLowerCase();
  if (p === 'ios') return '<span class="badge" style="background:#e3f2fd;color:#1565c0;font-size:11px;padding:2px 8px">iOS</span>';
  if (p === 'android') return '<span class="badge" style="background:#e8f5e9;color:#2e7d32;font-size:11px;padding:2px 8px">AOS</span>';
  return `<span class="badge" style="background:#f5f5f5;color:#888;font-size:11px;padding:2px 8px">${escapeHtml(platform)}</span>`;
}

/// The gold ledger as table rows. Shared by the five-row card on a user's
/// detail page and by the full-history page behind it, so the two cannot drift
/// into showing the same movement differently.
function renderGoldHistoryTable(history) {
  return `<div class="table-wrap"><table>
    <tr><th>일시</th><th>유형</th><th>내용</th><th>설명</th><th>변동</th></tr>
    ${history.map(item => {
              const delta = parseInt(item.goldDelta || 0);
              const positive = delta >= 0;
              // The app shows the player a localized category for each of
              // these; the backstage shows the same idea in one language.
              // Anything unmapped falls through as the raw source, which is
              // how a new one announces itself here.
              const sourceMap = {
                match: '게임',
                sk_match: '스컬킹',
                ll_match: '러브레터',
                mighty_match: '마이티',
                ad_reward: '광고',
                season_reward: '시즌',
                shop_purchase: '상점',
                mail: '우편함',
                coupon: '쿠폰',
                push_campaign: '이벤트',
                attendance: '출석',
                iap: '결제',
                iap_refund: '환불',
                admin: '어드민',
                admin_adjust: '어드민',
              };
              const sourceLabel = sourceMap[item.source] || item.source || '-';
              // Mirrors localizeGoldTitle on the client (l10n_helpers.dart) —
              // same title keys, same idea, one language. A raw key like
              // "mighty_casual_loss" is fine as a value to match on, but
              // nobody reading this table wants to decode it by hand.
              const titleMap = {
                leave_defeat: '탈주 패배', ranked_win: '랭크전 승리', casual_win: '일반전 승리',
                draw: '무승부 종료', ranked_loss: '랭크전 패배', casual_loss: '일반전 패배',
                ad_reward: '광고 보상', season_reward: '시즌 보상', shop_purchase: '상점 구매',
                iap_purchase: '골드 충전', iap_refund: '골드 환불', attendance: '출석 보상',
                sk_leave_defeat: '스컬킹 탈주 패배', sk_ranked_win: '스컬킹 랭크전 승리',
                sk_casual_win: '스컬킹 일반전 승리', sk_ranked_loss: '스컬킹 랭크전 패배',
                sk_casual_loss: '스컬킹 일반전 패배',
                ll_leave_defeat: '러브레터 탈주 패배', ll_win: '러브레터 승리', ll_loss: '러브레터 패배',
                mighty_leave_defeat: '마이티 탈주 패배', mighty_ranked_win: '마이티 랭크전 승리',
                mighty_casual_win: '마이티 일반전 승리', mighty_ranked_loss: '마이티 랭크전 패배',
                mighty_casual_loss: '마이티 일반전 패배', mighty_draw: '무승부 종료',
                bank_deposit_grant: '입금 확인', admin_grant: '관리자 지급', admin_deduct: '관리자 차감',
                push_campaign: '푸시이벤트 보상',
              };
              // 우편함 보상은 편지 제목이 곧 title — 발신자가 쓴 자유 텍스트라
              // 카테고리로 대체한다(클라이언트와 동일한 규칙).
              // 상점 구매는 "ko|en|de" 파이프 형식이라 한국어 이름만 꺼낸다.
              const contentLabel = item.source === 'mail'
                ? '우편함 수령'
                : (item.title && item.title.includes('|'))
                  ? item.title.split('|')[0] || item.title
                  : (titleMap[item.title] || item.title || '-');
              return `<tr>
                <td style="font-size:12px;color:#888">${formatDate(item.createdAt)}</td>
                <td><span class="badge" style="background:${positive ? '#e8f5e9' : '#fff3e0'};color:${positive ? '#2e7d32' : '#ef6c00'}">${escapeHtml(sourceLabel)}</span></td>
                <td style="font-weight:600">${escapeHtml(contentLabel)}</td>
                <td style="font-size:12px;color:#666">${escapeHtml(item.description || '-')}</td>
                <td style="font-weight:700;color:${positive ? '#2e7d32' : '#ef6c00'}">${positive ? '+' : ''}${delta.toLocaleString()}</td>
              </tr>`;
    }).join('')}
  </table></div>`;
}

/// A user's matches as table rows. Shared by the five-row card on their detail
/// page and by the full-history page behind it. Walk-outs, the three
/// rank-based games and Tichu's team layout each need their own row shape, and
/// keeping one copy is what stops the short list and the long one from
/// disagreeing about what a match was.
function renderUserMatchTable(matches) {
  return `<div class="table-wrap"><table>
    <tr><th>ID</th><th>게임</th><th>결과</th><th>점수/플레이어</th><th>유형</th><th>종료</th><th>날짜</th></tr>
    ${matches.map(m => {
            const resultBadge = m.isDraw
              ? '<span class="badge" style="background:#f5f5f5;color:#888">무승부</span>'
              : m.won
                ? '<span class="badge" style="background:#e8f5e9;color:#2e7d32">승</span>'
                : '<span class="badge" style="background:#ffebee;color:#c62828">패</span>';
            let endBadge = '<span class="badge" style="background:#e8f5e9;color:#2e7d32">정상</span>';
            if (m.endReason === 'leave') {
              endBadge = '<span class="badge" style="background:#fce4ec;color:#c62828">이탈</span>' + (m.deserterNickname ? '<br><span style="font-size:11px;color:#c62828">' + escapeHtml(m.deserterNickname) + '</span>' : '');
            } else if (m.endReason === 'timeout') {
              endBadge = '<span class="badge" style="background:#fff8e1;color:#f57f17">시간초과</span>' + (m.deserterNickname ? '<br><span style="font-size:11px;color:#f57f17">' + escapeHtml(m.deserterNickname) + '</span>' : '');
            }
            const rankedBadge = m.isRanked ? '<span class="badge" style="background:#fff3e0;color:#e65100">랭크</span>' : '<span class="badge" style="background:#f5f5f5;color:#999">일반</span>';
            // A walk-out from a match that kept running. It has no score, no
            // rank and no final roster — the row below would read p.score off
            // entries that only carry a nickname and print "undefined점
            // #undefined", and its endReason matches neither branch above so
            // it wore the green "정상" badge. It gets its own row.
            if (m.isMidGameLeave) {
              const table = Array.isArray(m.players) && m.players.length
                ? m.players.map(p => escapeHtml(p && p.nickname ? p.nickname : '?')).join(', ')
                : '-';
              const timedOut = m.endReason === 'mid_leave_timeout';
              // What it was, then how it happened — the same split the two
              // columns have for a finished match.
              const midBadge = '<span class="badge" style="background:#fbe9e7;color:#d84315">중도탈주</span>';
              const midEndBadge = timedOut
                ? '<span class="badge" style="background:#fff8e1;color:#f57f17">시간초과</span>'
                : '<span class="badge" style="background:#fce4ec;color:#c62828">직접 나감</span>';
              return `<tr>
              <td style="color:#888">L${m.id}</td>
              <td>${gameTypeBadge(m.gameType)}</td>
              <td>${midBadge}</td>
              <td style="font-size:12px">${table}${m.roomName ? '<br><span style="font-size:11px;color:#999">' + escapeHtml(m.roomName) + '</span>' : ''}</td>
              <td>${rankedBadge}</td>
              <td>${midEndBadge}</td>
              <td style="font-size:12px;color:#888">${formatDate(m.createdAt)}</td>
            </tr>`;
            }
            if (m.gameType === 'skull_king' || m.gameType === 'love_letter' || m.gameType === 'mighty') {
              const playersText = m.players ? m.players.map(p => escapeHtml(p.nickname) + '(' + p.score + '점 #' + p.rank + ')').join(', ') : '-';
              return `<tr>
              <td>${m.id}</td>
              <td>${gameTypeBadge(m.gameType)}</td>
              <td>${resultBadge} <span style="font-size:11px;color:#888">#${m.myRank} (${m.myScore}점)</span></td>
              <td style="font-size:12px">${playersText}</td>
              <td>${rankedBadge}</td>
              <td>${endBadge}</td>
              <td style="font-size:12px;color:#888">${formatDate(m.createdAt)}</td>
            </tr>`;
            }
            const myTeamStyle = m.myTeam === 'A' ? 'font-weight:700;color:#c62828' : 'font-weight:700;color:#1565c0';
            return `<tr>
              <td>${m.id}</td>
              <td>${gameTypeBadge(m.gameType)}</td>
              <td>${resultBadge}</td>
              <td style="font-size:12px"><span style="${m.myTeam === 'A' ? myTeamStyle : ''}">${escapeHtml(m.playerA1)}, ${escapeHtml(m.playerA2)}</span> <span style="font-weight:600">${m.teamAScore}:${m.teamBScore}</span> <span style="${m.myTeam === 'B' ? myTeamStyle : ''}">${escapeHtml(m.playerB1)}, ${escapeHtml(m.playerB2)}</span></td>
              <td>${rankedBadge}</td>
              <td>${endBadge}</td>
              <td style="font-size:12px;color:#888">${formatDate(m.createdAt)}</td>
            </tr>`;
  }).join('')}
  </table></div>`;
}

/// Prev / next for the backstage's paged history views. Deliberately not a
/// numbered pager: neither list has a total to number against — the gold
/// ledger is a UNION that would need a second full scan to count, and the
/// match list only knows whether one more page exists.
/// "2페이지 51–57번째" — or just the page number when the page is empty, since
/// an out-of-range page would otherwise announce "101–100번째".
/// Rows per page on every paged backstage list.
const PAGE_ROWS = 50;

function pageRangeLabel(page, offset, count) {
  const range = count > 0
    ? ` <span style="font-size:13px;color:#888;font-weight:400">${offset + 1}–${offset + count}번째</span>`
    : '';
  return `${page}페이지${range}`;
}

function pagerLinks(basePath, page, hasMore) {
  const link = (p, label, enabled) => enabled
    ? `<a class="btn" href="${basePath}?page=${p}">${label}</a>`
    : `<span class="btn" style="opacity:.4;pointer-events:none">${label}</span>`;
  return `<div style="display:flex;gap:8px;align-items:center;margin-top:14px">
    ${link(page - 1, '← 이전', page > 1)}
    ${link(page + 1, '다음 →', hasMore)}
  </div>`;
}

/// A user's shop purchases as table rows. Shared by the five-row card on their
/// detail page and the full list behind it.
function renderPurchaseTable(purchases) {
  return `<div class="table-wrap"><table>
    <tr><th>구매일</th><th>아이템</th><th>분류</th><th>가격</th><th>구분</th><th>상태</th><th>만료</th></tr>
    ${purchases.map(item => {
              const categoryColors = {
                banner: '#e3f2fd;color:#1565c0',
                title: '#fff3e0;color:#e65100',
                theme: '#e8eaf6;color:#283593',
                utility: '#fce4ec;color:#880e4f',
                card_skin: '#f1f8e9;color:#33691e',
              };
              const statusBadge = item.isActive
                ? '<span class="badge" style="background:#e8f5e9;color:#2e7d32">활성</span>'
                : '<span class="badge" style="background:#f5f5f5;color:#777">비활성</span>';
              const typeLabel = item.isPermanent ? '영구' : `${item.durationDays || '-'}일`;
              return `<tr>
                <td style="font-size:12px;color:#888">${formatDate(item.acquiredAt)}</td>
                <td>
                  <div style="font-weight:700">${escapeHtml(item.name)}</div>
                  <div class="muted mono" style="font-size:11px">${escapeHtml(item.itemKey)}</div>
                </td>
                <td><span class="badge" style="background:${categoryColors[item.category] || '#f5f5f5;color:#333'}">${escapeHtml(item.category)}</span>${item.isSeason ? ' <span class="badge" style="background:#e8f5e9;color:#2e7d32">시즌</span>' : ''}</td>
                <td style="font-weight:700;color:#d07a16">${formatNumber(item.price)}</td>
                <td>${typeLabel}</td>
                <td>${statusBadge}</td>
                <td style="font-size:12px;color:#888">${item.expiresAt ? formatDate(item.expiresAt) : '-'}</td>
              </tr>`;
    }).join('')}
  </table></div>`;
}

function formatDate(d) {
  if (!d) return '-';
  const dt = new Date(d);
  return dt.toLocaleString('ko-KR', { timeZone: 'Asia/Seoul' });
}

// sv-SE locale formats dates as YYYY-MM-DD; combined with an explicit
// KST timeZone this avoids the toLocaleString→Date round-trip that was
// silently shifting day labels near the KST-midnight boundary.
const _kstDateFmt = new Intl.DateTimeFormat('sv-SE', { timeZone: 'Asia/Seoul' });

// Read KST wall-clock components for any input the JS Date constructor
// accepts. Used wherever we render KST date+time on a non-KST host (prod
// is UTC) without going through the fragile toLocaleString round-trip.
const _kstPartsFmt = new Intl.DateTimeFormat('en-GB', {
  timeZone: 'Asia/Seoul',
  year: 'numeric', month: '2-digit', day: '2-digit',
  hour: '2-digit', minute: '2-digit', second: '2-digit', hour12: false,
});
function kstParts(d) {
  const dt = new Date(d);
  if (Number.isNaN(dt.getTime())) return null;
  const out = {};
  for (const p of _kstPartsFmt.formatToParts(dt)) out[p.type] = p.value;
  if (out.hour === '24') out.hour = '00';
  return out;
}

function formatDateInput(d) {
  if (!d) return '';
  const dt = new Date(d);
  if (isNaN(dt.getTime())) return '';
  return _kstDateFmt.format(dt);
}

/**
 * A `datetime-local` value in KST, for the admin forms.
 *
 * The form contract is "these fields are Korean wall-clock time", full stop.
 * Not the browser's timezone and not the server's: a `datetime-local` input
 * carries no offset, so `new Date(value)` on the server reads it in the
 * *server's* zone — production runs UTC, so a deadline typed as 23:59 was
 * being stored as 23:59Z and expiring at 08:59 the next morning in Seoul.
 * Local development hid it, because a KST dev box happens to read it right.
 *
 * formatDateInput is date-only and cannot be used here; a datetime-local with
 * no time silently drops the hour when the form is re-opened to edit.
 */
function formatDateTimeInputKst(d) {
  if (!d) return '';
  const dt = new Date(d);
  if (isNaN(dt.getTime())) return '';
  const p = {};
  for (const part of _kstPartsFmt.formatToParts(dt)) p[part.type] = part.value;
  return `${p.year}-${p.month}-${p.day}T${p.hour}:${p.minute}`;
}

/**
 * The inverse: a KST wall-clock string from a form back to a real instant.
 *
 * Returns a full ISO-8601 UTC string with the trailing 'Z' ("2026-08-18T21:
 * 00:00.000Z"), not a bare JS Date and not a naive "YYYY-MM-DD HH:MM:SS"
 * either — both of those broke one of this value's two consumers:
 *
 * - A raw Date object serializes to a TIMESTAMP WITHOUT TIME ZONE column
 *   using the DRIVER PROCESS's local timezone on write, but is read back
 *   treating the stored naive text as UTC — asymmetric, and on a KST dev
 *   host that lands the value 9 hours off (agrees by coincidence on a UTC
 *   prod host, which is how this went unnoticed).
 * - Some of these values (maintenance notice/window) never touch a DB
 *   column at all — server.js JSON.stringifies them straight into tc_config
 *   and the client re-parses that JSON with Dart's DateTime.parse(), which
 *   treats a string with no offset as LOCAL device time, not UTC. A naive
 *   string here (this function's previous fix for the point above) silently
 *   broke that path instead — same 9-hour class of bug, moved client-side.
 *
 * A 'Z'-suffixed string satisfies both: Postgres parses it as an absolute
 * instant and stores the equivalent naive value correctly since the pool's
 * session timezone is UTC (verified — see gotcha_timestamp_utc_kst), and
 * DateTime.parse() on the client correctly reads the 'Z' as UTC.
 */
function parseKstDateTimeInput(value) {
  if (!value) return null;
  const withSeconds = /T\d{2}:\d{2}$/.test(value) ? `${value}:00` : value;
  const dt = new Date(`${withSeconds}+09:00`);
  if (isNaN(dt.getTime())) return null;
  return dt.toISOString();
}

function kstDateKey(d) {
  return formatDateInput(d);
}

function pagination(page, total, limit, baseUrl) {
  const totalPages = Math.ceil(total / limit);
  if (totalPages <= 1) return '';
  const sep = baseUrl.includes('?') ? '&' : '?';
  const link = (i, label, active) =>
    `<a href="${baseUrl}${sep}page=${i}" class="${active ? 'active' : ''}">${label}</a>`;
  const gap = '<span style="padding:0 6px;color:#aaa">…</span>';
  // Windowed: first, last, and ±2 around the current page (with … gaps) so the
  // link count stays bounded regardless of table size.
  const WINDOW = 2;
  const shown = new Set([1, totalPages]);
  for (let i = page - WINDOW; i <= page + WINDOW; i++) {
    if (i >= 1 && i <= totalPages) shown.add(i);
  }
  const sorted = [...shown].sort((a, b) => a - b);
  let out = '<div class="pagination">';
  if (page > 1) out += link(page - 1, '‹', false);
  let prev = 0;
  for (const i of sorted) {
    if (i - prev > 1) out += gap;
    out += link(i, String(i), i === page);
    prev = i;
  }
  if (page < totalPages) out += link(page + 1, '›', false);
  out += '</div>';
  return out;
}

function escapeHtml(str) {
  if (!str) return '';
  return String(str).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;').replace(/'/g, '&#39;');
}

// Escapes a value for use inside a SINGLE-quoted JS string that itself lives in
// a DOUBLE-quoted HTML attribute, e.g. onsubmit="return confirm('HERE')".
// HTML-encoding alone is insufficient: the browser HTML-decodes the attribute
// before the JS parses, so a &#39; would turn back into ' and break the string.
// So we JS-escape (backslash) first, then HTML-attribute-escape the result.
function jsEscape(str) {
  if (!str) return '';
  return String(str)
    .replace(/\\/g, '\\\\')
    .replace(/'/g, "\\'")
    .replace(/\r/g, '\\r')
    .replace(/\n/g, '\\n')
    .replace(/&/g, '&amp;')
    .replace(/"/g, '&quot;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;');
}

function formatNumber(value) {
  const num = Number(value || 0);
  return Number.isFinite(num) ? num.toLocaleString('ko-KR') : '0';
}

// devicePlatform as the client reports it ('web' / 'ios' / 'android'), as a
// short badge. Anything else gets a dash rather than a guess: builds older
// than deviceInfo send nothing, and neither does the dev guest login, so an
// unknown value means "we were not told", not "some fourth platform".
function platformBadge(platform) {
  const known = {
    web: ['Web', '#42a5f5'],
    ios: ['iOS', '#6c63ff'],
    android: ['AOS', '#4caf50'],
  }[String(platform || '').toLowerCase()];
  if (!known) return '<span style="color:#c4bdb6">-</span>';
  const [label, color] = known;
  return `<span style="display:inline-block;padding:1px 7px;border-radius:9px;font-size:11px;font-weight:700;background:${color}1f;color:${color}">${label}</span>`;
}

function formatPercent(value, digits = 0) {
  const num = Number(value || 0);
  return `${num.toFixed(digits)}%`;
}

function pageHeader(title, subtitle = '', actions = '') {
  return `
    <div class="page-header">
      <div>
        <h1 class="page-title">${title}</h1>
        ${subtitle ? `<div class="page-subtitle">${subtitle}</div>` : ''}
      </div>
      ${actions ? `<div class="header-actions">${actions}</div>` : ''}
    </div>
  `;
}

function summaryStrip(items) {
  return `
    <div class="summary-strip">
      ${items.map(item => `
        <div class="summary-item">
          <div class="k">${escapeHtml(item.label)}</div>
          <div class="v"${item.valueColor ? ` style="color:${item.valueColor}"` : ''}>${item.value}</div>
          ${item.meta ? `<div class="meta">${item.meta}</div>` : ''}
        </div>
      `).join('')}
    </div>
  `;
}

function metricLine(name, value) {
  return `<div class="metric-inline"><span class="name">${escapeHtml(name)}</span><span class="num">${value}</span></div>`;
}

function buildDeltaMeta(currentValue, previousValue, suffix = '', digits = 1) {
  const current = Number(currentValue || 0);
  const previous = Number(previousValue || 0);
  if (!Number.isFinite(previous) || previous === 0) {
    return '비교 기준 없음';
  }
  const delta = ((current - previous) / previous) * 100;
  const sign = delta > 0 ? '+' : '';
  return `이전 기간 대비 ${sign}${delta.toFixed(digits)}%${suffix}`;
}

// Colored trend chip vs the previous equal-length period. Up=green, down=red
// (directional, per the dashboard convention). Returns a flat chip when there's
// no usable baseline (previous ≤ 0).
function deltaPill(current, previous) {
  const c = Number(current || 0);
  const p = Number(previous || 0);
  if (!Number.isFinite(p) || p <= 0) {
    return '<span class="delta flat">— 비교 없음</span>';
  }
  const d = ((c - p) / p) * 100;
  if (Math.abs(d) < 0.05) return '<span class="delta flat">— 0.0%</span>';
  const up = d > 0;
  return `<span class="delta ${up ? 'up' : 'down'}">${up ? '▲' : '▼'} ${up ? '+' : ''}${d.toFixed(1)}%</span>`;
}

// Sticky hero KPI strip: the few numbers that matter for the active tab, each
// as a big value + colored vs-previous-period delta. items: [{label, cur, prev,
// fmt?, color?}]. fmt defaults to formatNumber.
function heroRail(items) {
  if (!items || items.length === 0) return '';
  // 이번에도 이전에도 0인 지표는 내보내지 않는다. 안 쓰는 모드의 "0 · 이전 0 ·
  // 비교 없음" 이 제일 좋은 자리를 차지하고 있었다.
  const shown = items.filter((it) => it.keep
    || Number(it.cur || 0) !== 0
    || Number(it.prev || 0) !== 0);
  if (shown.length === 0) return '';
  const cells = shown.map((it) => {
    const fmt = it.fmt || ((n) => formatNumber(Number(n) || 0));
    const colorStyle = it.color ? ` style="color:${it.color}"` : '';
    return `<div class="hero-item">
      <div class="hk-label">${escapeHtml(it.label)}</div>
      <div class="hk-value"${colorStyle}>${fmt(it.cur)}</div>
      <div class="hk-delta">${deltaPill(it.cur, it.prev)}</div>
      <div class="hk-prev">이전 ${fmt(it.prev)}</div>
    </div>`;
  }).join('');
  return `<div class="sticky-kpi-rail hero-rail"><div class="hero-kpi">${cells}</div></div>`;
}

/**
 * 집계 구간 라벨.
 *
 * 표와 KPI가 formatDate 를 그대로 써서 일별 집계에도
 * "2026. 7. 28. 오전 12:00:00" 이 찍혔다. 시간 부분은 항상 자정이라
 * 아무 정보도 없으면서 칸만 넓게 잡아먹는다.
 */
function formatBucket(value, bucket = 'day') {
  const p = kstParts(new Date(value));
  if (!p) return '-';
  if (bucket === 'hour') return `${Number(p.month)}/${Number(p.day)} ${p.hour}시`;
  return `${p.month}-${p.day}`;
}

function gameTypeBadge(gameType) {
  if (gameType === 'skull_king') {
    return '<span class="badge" style="background:#ff7043;color:#fff">스컬킹</span>';
  }
  if (gameType === 'love_letter') {
    return '<span class="badge" style="background:#E91E63;color:#fff">러브레터</span>';
  }
  if (gameType === 'mighty') {
    return '<span class="badge" style="background:#1565C0;color:#fff">마이티</span>';
  }
  return '<span class="badge" style="background:#6c63ff;color:#fff">티츄</span>';
}

function mightySuitLabel(suit) {
  if (suit === 'spade') return '♠';
  if (suit === 'heart') return '♥';
  if (suit === 'diamond') return '♦';
  if (suit === 'club') return '♣';
  if (suit === 'no_trump') return 'NT';
  return suit || '-';
}

function renderAdminCardChip(cardId) {
  if (!cardId) return '<span style="color:#999">-</span>';
  let label = cardId;
  let style = 'background:#f0f0f0;color:#333;';
  if (cardId === 'mighty_joker') {
    label = 'Joker';
    style = 'background:#fff3e0;color:#e65100;font-weight:700;';
  } else if (cardId.startsWith('mighty_')) {
    const raw = cardId.replace('mighty_', '');
    const parts = raw.split('_');
    if (parts.length === 2) {
      label = `${mightySuitLabel(parts[0])}${parts[1]}`;
    }
    if (parts[0] === 'heart' || parts[0] === 'diamond') {
      style = 'background:#ffebee;color:#c62828;';
    } else {
      style = 'background:#eceff1;color:#263238;';
    }
  } else if (cardId.startsWith('special_')) {
    style = 'background:#fff3e0;color:#e65100;font-weight:700;';
  }
  return `<code style="${style}padding:2px 6px;border-radius:4px;font-size:11px;margin:1px;display:inline-block;">${escapeHtml(label)}</code>`;
}

function renderAdminRecentMatchesTable(matches, { compact = false } = {}) {
  if (!matches || matches.length === 0) return '<div class="empty">최근 매치 없음</div>';
  if (compact) return renderAdminRecentMatchesCompact(matches);
  return `<div class="table-wrap"><table>
    <tr><th>ID</th><th>게임</th><th>결과</th><th>점수/플레이어</th><th>유형</th><th>종료</th><th>날짜</th></tr>
    ${matches.map(m => {
      const endReason = m.end_reason || 'normal';
      let endBadge = '<span class="badge" style="background:#e8f5e9;color:#2e7d32">정상</span>';
      if (endReason === 'leave') {
        endBadge = `<span class="badge" style="background:#fce4ec;color:#c62828">이탈</span>${m.deserter_nickname ? `<br><span style="font-size:11px;color:#c62828">${escapeHtml(m.deserter_nickname)}</span>` : ''}`;
      } else if (endReason === 'timeout') {
        endBadge = `<span class="badge" style="background:#fff8e1;color:#f57f17">시간초과</span>${m.deserter_nickname ? `<br><span style="font-size:11px;color:#f57f17">${escapeHtml(m.deserter_nickname)}</span>` : ''}`;
      }
      const rankedBadge = m.is_ranked ? '<span class="badge" style="background:#fff3e0;color:#e65100">랭크</span>' : '<span class="badge" style="background:#f5f5f5;color:#999">일반</span>';
      if (m.game_type === 'skull_king' || m.game_type === 'love_letter' || m.game_type === 'mighty') {
        return `<tr>
          <td>${m.id}</td>
          <td>${gameTypeBadge(m.game_type)}</td>
          <td><span class="badge" style="background:#fff3e0;color:#e65100">${m.player_a2 || '?'}인</span></td>
          <td style="font-size:12px">${m.player_a1 ? escapeHtml(m.player_a1) : '-'}</td>
          <td>${rankedBadge}</td>
          <td>${endBadge}</td>
          <td style="font-size:12px;color:#888">${formatDate(m.created_at)}</td>
        </tr>`;
      }
      const isDraw = m.team_a_score === m.team_b_score;
      const winBadge = isDraw
        ? '<span class="badge" style="background:#f5f5f5;color:#888">무승부</span>'
        : m.winner_team === 'A'
          ? '<span class="badge" style="background:#ffebee;color:#c62828">A 승</span>'
          : '<span class="badge" style="background:#e3f2fd;color:#1565c0">B 승</span>';
      const aStyle = !isDraw && m.winner_team === 'A' ? 'font-weight:700;color:#c62828' : '';
      const bStyle = !isDraw && m.winner_team === 'B' ? 'font-weight:700;color:#1565c0' : '';
      return `<tr>
        <td>${m.id}</td>
        <td>${gameTypeBadge(m.game_type)}</td>
        <td>${winBadge}</td>
        <td style="font-size:12px"><span style="${aStyle}">${m.team_a_score}</span> : <span style="${bStyle}">${m.team_b_score}</span><br><span style="${aStyle}">${escapeHtml(m.player_a1)}, ${escapeHtml(m.player_a2)}</span> vs <span style="${bStyle}">${escapeHtml(m.player_b1)}, ${escapeHtml(m.player_b2)}</span></td>
        <td>${rankedBadge}</td>
        <td>${endBadge}</td>
        <td style="font-size:12px;color:#888">${formatDate(m.created_at)}</td>
      </tr>`;
    }).join('')}
  </table></div>`;
}

function dashboardActivityMeta(period = 'week', game = 'all') {
  const activityLabels = {
    today: { title: '오늘 게임량', range: '오늘 KST 기준' },
    week: { title: '주간 게임량', range: '최근 7일 KST 기준' },
    month: { title: '월간 게임량', range: '최근 30일 KST 기준' },
  };
  const activityGameLabels = {
    all: { label: '전체', title: '전체 게임량' },
    tichu: { label: '티츄', title: '티츄 게임량' },
    skull_king: { label: 'SK', title: 'SK 게임량' },
    love_letter: { label: 'LL', title: 'LL 게임량' },
    mighty: { label: '마이티', title: '마이티 게임량' },
  };
  const safePeriod = activityLabels[period] ? period : 'week';
  const safeGame = activityGameLabels[game] ? game : 'all';
  return {
    period: safePeriod,
    game: safeGame,
    periodLabel: activityLabels[safePeriod],
    gameLabel: activityGameLabels[safeGame],
  };
}

function dashboardActivityLink(period, game, label, active) {
  const href = `/tc-backstage/?activity=${encodeURIComponent(period)}&activityGame=${encodeURIComponent(game)}`;
  const apiHref = `/tc-backstage/dashboard/activity-top?activity=${encodeURIComponent(period)}&activityGame=${encodeURIComponent(game)}`;
  return `<a class="preset-link ${active ? 'active' : ''}" href="${href}" data-activity-filter="1" data-api-href="${apiHref}">${label}</a>`;
}

/**
 * 대시보드용 축약 매치 표.
 *
 * 전체 표를 반 폭 칸에 그대로 넣으면 플레이어 목록과 이탈자 닉네임이 세로로
 * 뭉개져 읽을 수 없다. 여기서는 한 줄로 자르고 전체 내용은 title 로 남긴다.
 */
function renderAdminRecentMatchesCompact(matches) {
  const line = (m) => {
    if (m.game_type === 'skull_king' || m.game_type === 'love_letter' || m.game_type === 'mighty') {
      return m.player_a1 || '-';
    }
    return `${m.team_a_score}:${m.team_b_score} · ${m.player_a1}, ${m.player_a2} vs ${m.player_b1}, ${m.player_b2}`;
  };
  return `<div class="table-wrap"><table>
    <tr><th>게임</th><th>내용</th><th>종료</th><th>시각</th></tr>
    ${matches.slice(0, 10).map((m) => {
      const reason = m.end_reason || 'normal';
      const end = reason === 'leave'
        ? `<span class="badge" style="background:#fce4ec;color:#c62828">이탈</span>`
        : reason === 'timeout'
          ? `<span class="badge" style="background:#fff8e1;color:#f57f17">시간초과</span>`
          : '<span style="color:#9a958c">정상</span>';
      const who = m.deserter_nickname ? ` ${escapeHtml(m.deserter_nickname)}` : '';
      const text = line(m);
      return `<tr>
        <td>${gameTypeBadge(m.game_type)}</td>
        <td class="cell-ellipsis" title="${escapeHtml(text)}" style="font-size:12px">${escapeHtml(text)}</td>
        <td class="cell-ellipsis" style="max-width:110px;font-size:12px" title="${escapeHtml((reason === 'normal' ? '정상' : reason) + who)}">${end}${who ? `<span style="color:#a8867d;font-size:11px">${who}</span>` : ''}</td>
        <td style="font-size:12px;color:#9a958c;white-space:nowrap">${formatTimeShort(m.created_at)}</td>
      </tr>`;
    }).join('')}
  </table></div>`;
}

/** 오늘이면 시:분, 그 전이면 월/일. 대시보드 표는 날짜 전체가 필요 없다. */
function formatTimeShort(d) {
  if (!d) return '-';
  const p = kstParts(new Date(d));
  if (!p) return '-';
  const today = kstParts(new Date());
  return (p.year === today.year && p.month === today.month && p.day === today.day)
    ? `${p.hour}:${p.minute}`
    : `${Number(p.month)}/${Number(p.day)}`;
}

function renderDashboardActivityTopContent(topPlayers, period = 'week', game = 'all') {
  const meta = dashboardActivityMeta(period, game);
  const activityFilter = ['today', 'week', 'month'].map(p => {
    const label = p === 'today' ? '오늘' : p === 'week' ? '주간' : '월간';
    return dashboardActivityLink(p, meta.game, label, p === meta.period);
  }).join('');
  const gameActivityFilter = [
    ['all', '전체'],
    ['tichu', '티츄'],
    ['skull_king', 'SK'],
    ['love_letter', 'LL'],
    ['mighty', '마이티'],
  ].map(([g, label]) => dashboardActivityLink(meta.period, g, label, g === meta.game)).join('');

  const table = topPlayers && topPlayers.length > 0
    ? `<div class="table-wrap"><table>
        <tr><th>#</th><th>닉네임</th><th>${meta.gameLabel.title}</th><th>게임별</th><th title="탈주 판을 포함한 가입 이후 전체 누적입니다 — 왼쪽 완주 집계와 기준이 다릅니다">누적 게임 ⓘ</th><th>레이팅</th><th>Lv</th></tr>
        ${topPlayers.map((p, i) => {
          const medal = i === 0 ? '🥇' : i === 1 ? '🥈' : i === 2 ? '🥉' : `${i + 1}`;
          const tichuGames = parseInt(p.tichu_games) || 0;
          const skGames = parseInt(p.sk_games) || 0;
          const llGames = parseInt(p.ll_games) || 0;
          const mightyGames = parseInt(p.mighty_games) || 0;
          const rankGames = meta.game === 'tichu'
            ? tichuGames
            : meta.game === 'skull_king'
              ? skGames
              : meta.game === 'love_letter'
                ? llGames
                : meta.game === 'mighty'
                  ? mightyGames
                  : parseInt(p.activity_games) || 0;
          const totalGamesAll = (parseInt(p.total_games) || 0) + (parseInt(p.sk_total_games) || 0) + (parseInt(p.ll_total_games) || 0) + (parseInt(p.mighty_total_games) || 0);
          return `<tr>
            <td style="text-align:center">${medal}</td>
            <td><a href="/tc-backstage/users/${encodeURIComponent(p.nickname)}" style="color:var(--orange-deep);text-decoration:none;font-weight:600">${escapeHtml(p.nickname)}</a></td>
            <td style="font-weight:800">${formatNumber(rankGames)}판</td>
            <td style="font-size:12px;color:#666;line-height:1.6">
              <span style="color:var(--orange-deep)">티츄 ${formatNumber(tichuGames)}</span> ·
              <span style="color:#ff7043">SK ${formatNumber(skGames)}</span> ·
              <span style="color:#E91E63">LL ${formatNumber(llGames)}</span> ·
              <span style="color:#1565C0">마이티 ${formatNumber(mightyGames)}</span>
            </td>
            <td>${formatNumber(totalGamesAll)}판</td>
            <td style="font-weight:700">${p.rating}</td>
            <td>${p.level}</td>
          </tr>`;
        }).join('')}
      </table></div>`
    : '<div class="empty">아직 플레이어 없음</div>';

  return `
    <div class="dash-head">
      <h2>플레이량 Top 10</h2>
      <span class="hint">${meta.periodLabel.range} · ${meta.gameLabel.label} · 완주한 판만</span>
    </div>
    <div class="preset-bar" style="margin-top:0;margin-bottom:6px">${activityFilter}</div>
    <div class="preset-bar" style="margin-top:0;margin-bottom:12px">${gameActivityFilter}</div>
    ${table}
  `;
}

// ===== Shop form helpers =====

function formatDatetimeLocal(d) {
  if (!d) return '';
  const p = kstParts(d);
  if (!p) return '';
  return `${p.year}-${p.month}-${p.day}T${p.hour}:${p.minute}`;
}

// Material icon names exposed in the admin visual editor. Keep in sync with
// the icon set the Flutter renderer recognises (lib/widgets/shop_visual.dart
// IconData mapping). Adding a new entry here without registering it on the
// client will fall back to a default icon.
const SHOP_VISUAL_ICONS = [
  'auto_awesome', 'local_florist', 'spa', 'wb_twilight', 'emoji_events',
  'cake', 'shield', 'flash_on', 'local_fire_department', 'anchor',
  'psychology', 'star', 'theater_comedy', 'military_tech', 'workspace_premium',
  'emoji_nature', 'security', 'sentiment_very_dissatisfied', 'visibility_off',
  'whatshot', 'ac_unit', 'diamond', 'blur_on', 'bolt', 'style', 'elderly',
  'cloud', 'wb_sunny', 'coffee', 'filter_vintage', 'nights_stay', 'park',
  'waves', 'icecream', 'brightness_7', 'healing', 'local_hospital',
  'analytics', 'restart_alt', 'handyman', 'flag', 'badge', 'palette',
  'card_giftcard', 'celebration', 'verified', 'rocket_launch', 'pets',
];

// effect_type values the server actually understands. Admin can choose a
// type from this list and tweak effect_value, but cannot invent a brand new
// effect category from the form (would need server-side handling).
// Categories the shop form offers. Same rule as SHOP_EFFECT_TYPES: a category
// missing here gets rewritten on save.
const SHOP_CATEGORIES = ['banner', 'title', 'theme', 'card_skin', 'utility', 'feature'];

const SHOP_EFFECT_TYPES = [
  'leave_count_reduce', 'leave_count_reset',
  'nickname_change', 'stats_reset',
  'season_stats_reset', 'tichu_season_stats_reset',
  'sk_season_stats_reset', 'mighty_season_stats_reset',
  // Entitlements. These MUST be listed: the edit form writes back whatever the
  // select holds, so a type missing here is silently cleared the first time
  // anyone opens the item — which un-gates it (the version check keys off
  // effect_type) and breaks the feature it grants.
  'profile_photo', 'profile_private', 'custom_title',
  'top_card_counter', 'mighty_trump_counter', 'mighty_prev_trick',
];

function _normalizeHexColor(input, fallback) {
  if (typeof input !== 'string') return fallback;
  const m = input.trim().match(/^#?([0-9a-fA-F]{6})$/);
  return m ? `#${m[1].toUpperCase()}` : fallback;
}

// Build the visual JSON object from the form body. Returns null when the
// form opts out of visual config so the caller can leave metadata.visual
// untouched (skipping the field in the form preserves admin's previous
// edits if the route re-submits).
function buildVisualFromBody(body) {
  if (body.visual_disabled === 'on') return null;
  const icon = (body.visual_icon || '').toString().trim();
  const iconColor   = _normalizeHexColor(body.visual_iconColor,   '#666666');
  const borderColor = _normalizeHexColor(body.visual_borderColor, '#DDDDDD');
  const bgKind = body.visual_bg_kind === 'solid' ? 'solid' : 'gradient';
  const thumbnail = { icon: icon || 'flag', iconColor, borderColor };
  if (bgKind === 'solid') {
    thumbnail.background = {
      kind: 'solid',
      color: _normalizeHexColor(body.visual_bg_solid, '#FFFFFF'),
    };
  } else {
    const stop0 = _normalizeHexColor(body.visual_bg_stop0, '#FFFFFF');
    const stop1 = _normalizeHexColor(body.visual_bg_stop1, '#EEEEEE');
    const angle = parseInt(body.visual_bg_angle, 10);
    thumbnail.background = {
      kind: 'gradient',
      angle: Number.isFinite(angle) ? Math.max(0, Math.min(360, angle)) : 0,
      stops: [{ color: stop0, at: 0.0 }, { color: stop1, at: 1.0 }],
    };
  }
  const out = { version: 1, thumbnail };
  if (body.visual_preview_enabled === 'on') {
    const p0 = _normalizeHexColor(body.visual_preview_stop0, '#FFFFFF');
    const p1 = _normalizeHexColor(body.visual_preview_stop1, '#EEEEEE');
    const pAngle = parseInt(body.visual_preview_angle, 10);
    out.preview = {
      background: {
        kind: 'gradient',
        angle: Number.isFinite(pAngle) ? Math.max(0, Math.min(360, pAngle)) : 0,
        stops: [{ color: p0, at: 0.0 }, { color: p1, at: 1.0 }],
      },
    };
  }
  if (body.visual_text_color) {
    out.text = { color: _normalizeHexColor(body.visual_text_color, '#FFFFFF') };
  }
  return out;
}

function shopForm(action, values, isEdit = false) {
  const v = (key, def = '') => {
    const val = values[key];
    if (val === undefined || val === null) return def;
    return val;
  };
  const checked = (key, def = false) => {
    const val = values[key];
    if (val === undefined || val === null) return def ? 'checked' : '';
    if (val === 'on' || val === true || val === 't') return 'checked';
    return '';
  };
  const categories = SHOP_CATEGORIES;
  // An unknown current value is kept as its own option rather than dropped:
  // the form writes back what the select holds, so a missing option silently
  // re-categorises the item on save (this is how the profile passes ended up
  // filed under 배너).
  const withCurrent = (list, current) =>
    current && !list.includes(current) ? [current, ...list] : list;
  const categoryOptions = withCurrent(categories, v('category')).map(c =>
    `<option value="${c}" ${v('category') === c ? 'selected' : ''}>${c}</option>`
  ).join('');

  // Pull existing visual (from row metadata) so the editor pre-fills
  let visual = null;
  if (values && values.metadata && typeof values.metadata === 'object') {
    visual = values.metadata.visual || null;
  } else if (typeof values?.metadata === 'string') {
    try { visual = JSON.parse(values.metadata)?.visual || null; } catch (_) { /* noop */ }
  }
  // Form fields can also override directly (re-render after validation error)
  const formVisual = (key, def) => {
    if (values[`visual_${key}`] !== undefined) return values[`visual_${key}`];
    return def;
  };
  const t = visual?.thumbnail || {};
  const bg = t.background || { kind: 'gradient', stops: [{}, {}] };
  const stop0 = bg.stops?.[0]?.color || '#FFFFFF';
  const stop1 = bg.stops?.[1]?.color || '#EEEEEE';
  const previewBg = visual?.preview?.background;
  const pStop0 = previewBg?.stops?.[0]?.color || stop0;
  const pStop1 = previewBg?.stops?.[1]?.color || stop1;

  const iconName       = formVisual('icon', t.icon || 'flag');
  const iconColor      = formVisual('iconColor',   t.iconColor   || '#666666');
  const borderColor    = formVisual('borderColor', t.borderColor || '#DDDDDD');
  const bgKind         = formVisual('bg_kind', bg.kind || 'gradient');
  const bgAngle        = formVisual('bg_angle', bg.angle ?? 0);
  const bgStop0        = formVisual('bg_stop0', stop0);
  const bgStop1        = formVisual('bg_stop1', stop1);
  const bgSolid        = formVisual('bg_solid', stop0);
  const previewEnabled = formVisual('preview_enabled', visual?.preview ? 'on' : '') === 'on';
  const previewStop0   = formVisual('preview_stop0', pStop0);
  const previewStop1   = formVisual('preview_stop1', pStop1);
  const previewAngle   = formVisual('preview_angle', previewBg?.angle ?? bg.angle ?? 0);
  const textColor      = formVisual('text_color', visual?.text?.color || '');

  const iconOptions = SHOP_VISUAL_ICONS.map(i => `<option value="${i}">`).join('');
  const effectOptions = withCurrent(['', ...SHOP_EFFECT_TYPES], v('effect_type', '')).map(e =>
    `<option value="${e}" ${v('effect_type', '') === e ? 'selected' : ''}>${e || '-'}</option>`
  ).join('');

  return `<form method="POST" action="${action}" id="shopItemForm">
    <div class="form-grid">
      <label>아이템 키</label>
      <input type="text" name="item_key" value="${escapeHtml(v('item_key'))}" ${isEdit ? 'readonly style="background:#f0f0f0"' : 'required'} placeholder="예: banner_new">
      <label>이름 (한국어)</label>
      <input type="text" name="name_ko" value="${escapeHtml(v('name_ko'))}" required placeholder="아이템 이름 (한국어)">
      <label>이름 (English)</label>
      <input type="text" name="name_en" value="${escapeHtml(v('name_en'))}" placeholder="Item name (English)">
      <label>이름 (Deutsch)</label>
      <input type="text" name="name_de" value="${escapeHtml(v('name_de'))}" placeholder="Artikelname (Deutsch)">
      <label>설명 (한국어)</label>
      <textarea name="description_ko" rows="2" style="padding:10px;border:1px solid #ddd;border-radius:8px;font-size:14px;font-family:inherit" placeholder="아이템 설명 (선택)">${escapeHtml(v('description_ko'))}</textarea>
      <label>설명 (English)</label>
      <textarea name="description_en" rows="2" style="padding:10px;border:1px solid #ddd;border-radius:8px;font-size:14px;font-family:inherit" placeholder="Item description (optional)">${escapeHtml(v('description_en'))}</textarea>
      <label>설명 (Deutsch)</label>
      <textarea name="description_de" rows="2" style="padding:10px;border:1px solid #ddd;border-radius:8px;font-size:14px;font-family:inherit" placeholder="Artikelbeschreibung (optional)">${escapeHtml(v('description_de'))}</textarea>
      <label>가격</label>
      <input type="number" name="price" value="${v('price', 0)}" min="0" style="padding:10px;border:1px solid #ddd;border-radius:8px;font-size:14px">
      <label>구매 가능</label>
      <input type="checkbox" name="is_purchasable" ${checked('is_purchasable', true)} style="width:20px;height:20px">
      <label style="grid-column:1/-1;margin-top:6px;padding-top:14px;border-top:1px solid #eee;font-weight:700">
        아이템 구조
        <span style="font-weight:400;color:#888;font-size:12px">
          — 분류·효과·기간. 판매를 켜고 끄거나 가격·문구만 고칠 때는 건드릴 필요가 없습니다.
        </span>
      </label>
      ${isEdit ? `<label>구조 수정</label>
      <div style="display:flex;align-items:center;gap:8px">
        <input type="checkbox" name="structure" id="structureLock"
          style="width:20px;height:20px" onchange="toggleStructure(this.checked)">
        <span style="font-size:12px;color:#888" id="structureHint">잠겨 있습니다. 체크하면 아래 값을 저장에 포함합니다.</span>
      </div>` : `<input type="hidden" name="structure" value="on">`}
      <label>분류</label>
      <select name="category" id="shopCategory" ${isEdit ? 'disabled' : ''} data-structure style="padding:10px;border:1px solid #ddd;border-radius:8px;font-size:14px">${categoryOptions}</select>
      <label>영구</label>
      <input type="checkbox" name="is_permanent" ${checked('is_permanent', true)} ${isEdit ? 'disabled' : ''} data-structure style="width:20px;height:20px">
      <label>기간 (일)</label>
      <input type="number" name="duration_days" value="${v('duration_days', '')}" min="1" ${isEdit ? 'disabled' : ''} data-structure style="padding:10px;border:1px solid #ddd;border-radius:8px;font-size:14px" placeholder="영구 아이템이면 비워두세요">
      <label>시즌 아이템</label>
      <input type="checkbox" name="is_season" ${checked('is_season', false)} ${isEdit ? 'disabled' : ''} data-structure style="width:20px;height:20px">
      <label>효과 유형</label>
      <select name="effect_type" ${isEdit ? 'disabled' : ''} data-structure style="padding:10px;border:1px solid #ddd;border-radius:8px;font-size:14px">${effectOptions}</select>
      <label>효과 수치</label>
      <input type="number" name="effect_value" value="${v('effect_value', '')}" ${isEdit ? 'disabled' : ''} data-structure style="padding:10px;border:1px solid #ddd;border-radius:8px;font-size:14px" placeholder="해당 효과의 수치 (예: 카운트 감소량)">
      <label>판매 시작</label>
      <input type="datetime-local" name="sale_start" value="${formatDatetimeLocal(v('sale_start'))}" style="padding:10px;border:1px solid #ddd;border-radius:8px;font-size:14px">
      <label>판매 종료</label>
      <input type="datetime-local" name="sale_end" value="${formatDatetimeLocal(v('sale_end'))}" style="padding:10px;border:1px solid #ddd;border-radius:8px;font-size:14px">
      <label>NEW 표시 기한
        <span style="font-weight:400;color:#888;font-size:12px;display:block">비워두면 NEW 배지 없음. 이 시각까지 상점 맨 위에 뜹니다.</span>
      </label>
      <input type="datetime-local" name="new_until" value="${formatDatetimeLocal(v('new_until'))}" style="padding:10px;border:1px solid #ddd;border-radius:8px;font-size:14px">
    </div>

    <h3 style="margin-top:24px;margin-bottom:8px">시각 (썸네일)</h3>
    <div class="muted" style="margin-bottom:12px">상점 카드 미리보기에 사용. 옛 앱은 무시하니 새 아이템도 안전합니다.</div>
    <div style="display:grid;grid-template-columns:1fr 220px;gap:24px;align-items:start">
      <div class="form-grid">
        <label>아이콘</label>
        <input list="visualIconList" name="visual_icon" value="${escapeHtml(iconName)}" placeholder="예: auto_awesome" style="padding:10px;border:1px solid #ddd;border-radius:8px;font-size:14px">
        <datalist id="visualIconList">${iconOptions}</datalist>
        <label>아이콘 색</label>
        <input type="color" name="visual_iconColor" value="${escapeHtml(iconColor)}" style="height:40px;width:100%">
        <label>테두리 색</label>
        <input type="color" name="visual_borderColor" value="${escapeHtml(borderColor)}" style="height:40px;width:100%">
        <label>배경 종류</label>
        <select name="visual_bg_kind" id="visualBgKind" style="padding:10px;border:1px solid #ddd;border-radius:8px;font-size:14px">
          <option value="gradient" ${bgKind === 'gradient' ? 'selected' : ''}>그라데이션</option>
          <option value="solid" ${bgKind === 'solid' ? 'selected' : ''}>단색</option>
        </select>
        <label class="visualGradientOnly">그라데이션 시작</label>
        <input type="color" name="visual_bg_stop0" value="${escapeHtml(bgStop0)}" class="visualGradientOnly" style="height:40px;width:100%">
        <label class="visualGradientOnly">그라데이션 끝</label>
        <input type="color" name="visual_bg_stop1" value="${escapeHtml(bgStop1)}" class="visualGradientOnly" style="height:40px;width:100%">
        <label class="visualGradientOnly">각도 (0~360°)</label>
        <input type="number" name="visual_bg_angle" value="${bgAngle}" min="0" max="360" class="visualGradientOnly" style="padding:10px;border:1px solid #ddd;border-radius:8px;font-size:14px">
        <label class="visualSolidOnly">단색</label>
        <input type="color" name="visual_bg_solid" value="${escapeHtml(bgSolid)}" class="visualSolidOnly" style="height:40px;width:100%">
        <label>제목/라벨 색 (선택)</label>
        <input type="color" name="visual_text_color" value="${escapeHtml(textColor || '#FFFFFF')}" style="height:40px;width:100%">
      </div>
      <div>
        <div class="muted" style="font-size:11px;margin-bottom:6px">미리보기</div>
        <div id="visualPreviewCard" style="border-radius:14px;padding:18px;text-align:center;border:2px solid #ddd;min-height:90px;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:6px">
          <span class="material-icons" id="visualPreviewIcon" style="font-size:36px">flag</span>
          <div id="visualPreviewLabel" style="font-size:12px;font-weight:600;color:#444">미리보기</div>
        </div>
      </div>
    </div>

    <h3 style="margin-top:20px;margin-bottom:8px">시각 (인게임 미리보기 — 배너 한정)</h3>
    <label style="display:flex;align-items:center;gap:8px;margin-bottom:8px">
      <input type="checkbox" name="visual_preview_enabled" ${previewEnabled ? 'checked' : ''} id="visualPreviewToggle">
      <span>인게임에서 다른 그라데이션을 사용 (체크하지 않으면 썸네일 그라데이션 사용)</span>
    </label>
    <div id="visualPreviewSection" class="form-grid" style="${previewEnabled ? '' : 'display:none'}">
      <label>인게임 시작 색</label>
      <input type="color" name="visual_preview_stop0" value="${escapeHtml(previewStop0)}" style="height:40px;width:100%">
      <label>인게임 끝 색</label>
      <input type="color" name="visual_preview_stop1" value="${escapeHtml(previewStop1)}" style="height:40px;width:100%">
      <label>인게임 각도 (0~360°)</label>
      <input type="number" name="visual_preview_angle" value="${previewAngle}" min="0" max="360" style="padding:10px;border:1px solid #ddd;border-radius:8px;font-size:14px">
    </div>
    <div id="visualPreviewBox" style="margin-top:8px;border-radius:14px;height:64px;border:1px solid #ddd;display:${previewEnabled ? 'block' : 'none'}"></div>

    <div style="margin-top:24px">
      <button type="submit" class="btn btn-primary">${isEdit ? '저장' : '추가'}</button>
    </div>

    <link rel="stylesheet" href="https://fonts.googleapis.com/icon?family=Material+Icons">
    <script>
      // Structural fields stay disabled until asked for. Disabled inputs are not
      // submitted, and the server writes only what it receives — so a locked
      // form physically cannot change what the item is.
      function toggleStructure(on) {
        document.querySelectorAll('[data-structure]').forEach(function (el) {
          el.disabled = !on;
        });
        var hint = document.getElementById('structureHint');
        if (hint) {
          hint.textContent = on
            ? '분류·효과·기간이 저장에 포함됩니다. 판매 중인 아이템이면 유저에게 보이는 위치가 바뀔 수 있습니다.'
            : '잠겨 있습니다. 체크하면 아래 값을 저장에 포함합니다.';
          hint.style.color = on ? '#c62828' : '#888';
        }
      }
      (function() {
        const previewCard  = document.getElementById('visualPreviewCard');
        const previewIcon  = document.getElementById('visualPreviewIcon');
        const previewLabel = document.getElementById('visualPreviewLabel');
        const bgKindSel    = document.getElementById('visualBgKind');
        const previewToggle = document.getElementById('visualPreviewToggle');
        const previewSection = document.getElementById('visualPreviewSection');
        const previewBox    = document.getElementById('visualPreviewBox');
        const $ = (name) => document.querySelector('[name="' + name + '"]');
        const setVis = (sel, on) => document.querySelectorAll(sel).forEach(el => el.style.display = on ? '' : 'none');
        function applyKind() {
          const kind = bgKindSel.value;
          setVis('.visualGradientOnly', kind === 'gradient');
          setVis('.visualSolidOnly',    kind === 'solid');
          render();
        }
        function applyPreviewToggle() {
          const on = previewToggle.checked;
          previewSection.style.display = on ? '' : 'none';
          previewBox.style.display = on ? 'block' : 'none';
          render();
        }
        function render() {
          const icon   = $('visual_icon').value || 'flag';
          const iconC  = $('visual_iconColor').value;
          const border = $('visual_borderColor').value;
          const text   = $('visual_text_color').value;
          previewIcon.textContent = icon;
          previewIcon.style.color = iconC;
          previewCard.style.border = '2px solid ' + border;
          previewLabel.style.color = text;
          if (bgKindSel.value === 'solid') {
            previewCard.style.background = $('visual_bg_solid').value;
          } else {
            const a = parseInt($('visual_bg_angle').value, 10) || 0;
            previewCard.style.background =
              'linear-gradient(' + a + 'deg, ' + $('visual_bg_stop0').value + ', ' + $('visual_bg_stop1').value + ')';
          }
          if (previewToggle.checked) {
            const pa = parseInt($('visual_preview_angle').value, 10) || 0;
            previewBox.style.background =
              'linear-gradient(' + pa + 'deg, ' + $('visual_preview_stop0').value + ', ' + $('visual_preview_stop1').value + ')';
          }
        }
        bgKindSel.addEventListener('change', applyKind);
        previewToggle.addEventListener('change', applyPreviewToggle);
        document.querySelectorAll('[name^="visual_"]').forEach(el => el.addEventListener('input', render));
        applyKind();
        applyPreviewToggle();
        render();
      })();
    </script>
  </form>`;
}

/**
 * Form body → update payload.
 *
 * What an item IS (분류/효과/기간/시즌) only travels when the form says it was
 * unlocked, via the hidden `structure` marker. Everything structural is
 * otherwise left out of the payload entirely, and updateShopItem writes only
 * what it is given — so the everyday edit (이름/가격/판매 여부) cannot reshape
 * the item even if a field fails to render or a browser drops it.
 *
 * The create form always sends the marker: a new row has to state what it is.
 */
function parseShopFormBody(body) {
  const data = {
    item_key: body.item_key || '',
    name_ko: body.name_ko || '',
    name_en: body.name_en || '',
    name_de: body.name_de || '',
    description_ko: body.description_ko || '',
    description_en: body.description_en || '',
    description_de: body.description_de || '',
    price: parseInt(body.price) || 0,
    is_purchasable: body.is_purchasable === 'on',
    // datetime-local gives a naive "YYYY-MM-DDTHH:MM" with no timezone — the
    // admin typed it as KST, so it must go through the same KST→UTC parse as
    // every other admin date field, or it lands 9 hours off (server/DB run UTC).
    sale_start: parseKstDateTimeInput(body.sale_start),
    sale_end: parseKstDateTimeInput(body.sale_end),
    new_until: parseKstDateTimeInput(body.new_until),
    visual: buildVisualFromBody(body),
  };
  if (body.structure === 'on') {
    data.category = body.category || 'banner';
    data.is_permanent = body.is_permanent === 'on';
    data.duration_days = body.duration_days ? parseInt(body.duration_days) : null;
    data.is_season = body.is_season === 'on';
    data.effect_type = body.effect_type || null;
    data.effect_value = body.effect_value ? parseInt(body.effect_value) : null;
  }
  return data;
}

const GOLD_PRODUCT_MSG = {
  db_product_id_exists: '이미 존재하는 product_id 입니다',
  db_product_add_failed: '상품 추가에 실패했습니다',
  db_product_update_failed: '상품 수정에 실패했습니다',
  db_product_delete_failed: '상품 삭제에 실패했습니다',
  db_product_not_found: '상품을 찾을 수 없습니다',
};

function goldProductForm(action, v = {}, isEdit = false) {
  const val = (k, d = '') => (v[k] === undefined || v[k] === null ? d : v[k]);
  const platform = val('platform', 'both');
  const platformOpt = (p, label) =>
    `<option value="${p}" ${platform === p ? 'selected' : ''}>${label}</option>`;
  const activeChecked = (v.is_active === true || v.is_active === 'on' || v.is_active === 't') ? 'checked' : '';
  return `<form method="POST" action="${action}" id="goldProductForm">
    <div class="form-grid">
      <label>Product ID</label>
      <input type="text" name="product_id" value="${escapeHtml(String(val('product_id')))}" ${isEdit ? '' : 'required'}
             placeholder="예: jiny.tichu.gold1" style="padding:10px;border:1px solid #ddd;border-radius:8px;font-size:14px;font-family:monospace">
      <label>기본 골드</label>
      <input type="number" name="gold_amount" value="${val('gold_amount', 0)}" min="0" style="padding:10px;border:1px solid #ddd;border-radius:8px;font-size:14px">
      <label>보너스 골드</label>
      <input type="number" name="bonus_gold" value="${val('bonus_gold', 0)}" min="0" style="padding:10px;border:1px solid #ddd;border-radius:8px;font-size:14px">
      <label>플랫폼</label>
      <select name="platform" style="padding:10px;border:1px solid #ddd;border-radius:8px;font-size:14px">
        ${platformOpt('both', '양쪽(both)')}${platformOpt('ios', 'iOS')}${platformOpt('android', 'Android')}
      </select>
      <label>라벨 (한국어)</label>
      <input type="text" name="label_ko" value="${escapeHtml(String(val('label_ko')))}" placeholder="예: 골드 2,000" style="padding:10px;border:1px solid #ddd;border-radius:8px;font-size:14px">
      <label>라벨 (English)</label>
      <input type="text" name="label_en" value="${escapeHtml(String(val('label_en')))}" placeholder="2,000 Gold" style="padding:10px;border:1px solid #ddd;border-radius:8px;font-size:14px">
      <label>라벨 (Deutsch)</label>
      <input type="text" name="label_de" value="${escapeHtml(String(val('label_de')))}" placeholder="2.000 Gold" style="padding:10px;border:1px solid #ddd;border-radius:8px;font-size:14px">
      <label>노출 순서</label>
      <input type="number" name="sort_order" value="${val('sort_order', 0)}" style="padding:10px;border:1px solid #ddd;border-radius:8px;font-size:14px">
      <label>활성화 (체크해야 앱에 노출)</label>
      <input type="checkbox" name="is_active" ${activeChecked} style="width:20px;height:20px">
    </div>
    <p style="color:#777;font-size:12px;margin-top:10px">가격·통화는 스토어 콘솔에서 설정되며 앱이 런타임에 조회합니다. 여기서는 product_id와 지급 골드만 관리합니다. 비활성 상품은 앱에 노출되지 않습니다.</p>
    <button type="submit" class="btn btn-primary" style="margin-top:14px">${isEdit ? '수정 저장' : '상품 추가'}</button>
  </form>`;
}

function parseGoldProductFormBody(body) {
  return {
    product_id: (body.product_id || '').trim(),
    gold_amount: parseInt(body.gold_amount) || 0,
    bonus_gold: parseInt(body.bonus_gold) || 0,
    platform: ['both', 'ios', 'android'].includes(body.platform) ? body.platform : 'both',
    label_ko: body.label_ko || '',
    label_en: body.label_en || '',
    label_de: body.label_de || '',
    sort_order: parseInt(body.sort_order) || 0,
    is_active: body.is_active === 'on',
  };
}

// ===== Route handler =====

async function handleAdminRoute(req, res, url, pathname, method, lobby, wss, maintenanceFns = {}) {
  const { getMaintenanceConfig, setMaintenanceConfig, getMaintenanceStatus, sendPushNotification, sendBroadcastPush, probeFcmTokens, runGoogleVoidedPoll, cleanupExpiredProfilePhotos, closeRoom, broadcastRoomList, getPhotoScreening, setPhotoScreening, getCustomTitleWords, setCustomTitleWords,
    getAttendancePushSwitch, setAttendancePushSwitch } = maintenanceFns;
  // 어드민 화면 장식 이미지(드래곤 마스코트). 로그인 화면에도 쓰므로 인증 없이 내려 준다.
  if (pathname.startsWith('/tc-backstage/_a/') && method === 'GET') {
    const name = pathname.slice('/tc-backstage/_a/'.length);
    if (!/^[a-z0-9_]+\.(webp|png|svg)$/.test(name)) { res.writeHead(404); return res.end(); }
    try {
      const buf = fs.readFileSync(path.join(__dirname, 'admin_assets', name));
      res.writeHead(200, {
        'Content-Type': name.endsWith('.svg') ? 'image/svg+xml' : name.endsWith('.png') ? 'image/png' : 'image/webp',
        'Cache-Control': 'public, max-age=86400',
      });
      return res.end(buf);
    } catch {
      res.writeHead(404);
      return res.end();
    }
  }

  // Login page (no auth required)
  if (pathname === '/tc-backstage/login') {
    if (method === 'GET') {
      return html(res, loginPage());
    }
    if (method === 'POST') {
      const ip = loginClientIp(req);
      const now = Date.now();
      const rec = loginAttempts.get(ip);
      if (rec && rec.lockedUntil && rec.lockedUntil > now) {
        const mins = Math.ceil((rec.lockedUntil - now) / 60000);
        return html(res, loginPage(`로그인 시도가 너무 많습니다. ${mins}분 후 다시 시도하세요.`));
      }
      const body = await parseBody(req);
      const admin = await verifyAdmin(body.username || '', body.password || '');
      if (!admin) {
        // Accumulate failures within the window; lock once threshold is hit.
        const r = (rec && (now - rec.firstAt) < LOGIN_WINDOW_MS) ? rec : { count: 0, firstAt: now };
        r.count += 1;
        if (r.count >= LOGIN_MAX_FAILS) r.lockedUntil = now + LOGIN_LOCK_MS;
        loginAttempts.set(ip, r);
        const left = Math.max(0, LOGIN_MAX_FAILS - r.count);
        return html(res, loginPage(r.lockedUntil
          ? `로그인 시도가 너무 많습니다. 15분 후 다시 시도하세요.`
          : `잘못된 로그인 정보입니다 (남은 시도 ${left}회)`));
      }
      loginAttempts.delete(ip); // success clears the counter
      const token = crypto.randomBytes(32).toString('hex');
      sessions.set(token, { username: admin.username, createdAt: Date.now() });
      setSessionCookie(res, token);
      return redirect(res, '/tc-backstage/');
    }
  }

  // Logout
  if (pathname === '/tc-backstage/logout') {
    const cookie = req.headers.cookie || '';
    const match = cookie.match(/tc_admin_session=([^;]+)/);
    if (match) sessions.delete(match[1]);
    clearSessionCookie(res);
    return redirect(res, '/tc-backstage/login');
  }

  // All other routes require auth
  const sessionInfo = getSessionFromCookie(req);
  if (!sessionInfo) {
    return redirect(res, '/tc-backstage/login');
  }
  sessionInfo.session.createdAt = Date.now();
  setSessionCookie(res, sessionInfo.token);

  // 사이드바 아래쪽에 보여 줄 접속 현황 — 페이지를 열 때마다 새로 센다.
  try {
    const rooms = lobby ? lobby.getRoomList() : [];
    liveNow = {
      users: wss ? wss.clients.size : 0,
      rooms: rooms.length,
      games: rooms.filter((r) => r.gameInProgress).length,
    };
  } catch { liveNow = null; }

  // Live server log stream (Server-Sent Events). Inherits the admin cookie
  // auth gate above. X-Accel-Buffering:no defeats nginx proxy buffering so
  // lines arrive immediately without any nginx config change.
  if (pathname === '/tc-backstage/logs/stream' && method === 'GET') {
    res.writeHead(200, {
      'Content-Type': 'text/event-stream; charset=utf-8',
      'Cache-Control': 'no-cache, no-transform',
      Connection: 'keep-alive',
      'X-Accel-Buffering': 'no',
    });
    // EventSource auto-resends the last id it saw on reconnect; replay only
    // what was missed so a dropped connection doesn't lose or duplicate lines.
    const lastId = parseInt(req.headers['last-event-id'], 10) || 0;
    const send = (e) => {
      res.write(`id: ${e.seq}\nevent: log\ndata: ${JSON.stringify(e)}\n\n`);
    };
    for (const e of logBuffer.snapshot(lastId)) send(e);
    const unsubscribe = logBuffer.subscribe(send);
    const heartbeat = setInterval(() => res.write(': ping\n\n'), 25000);
    const cleanup = () => {
      clearInterval(heartbeat);
      unsubscribe();
    };
    req.on('close', cleanup);
    req.on('error', cleanup);
    return;
  }

  if (pathname === '/tc-backstage/logs' && method === 'GET') {
    return html(res, serverLogsPage());
  }

  if (pathname === '/tc-backstage/dashboard/activity-top' && method === 'GET') {
    const activityPeriod = ['today', 'week', 'month'].includes(url.searchParams.get('activity'))
      ? url.searchParams.get('activity')
      : 'week';
    const activityGame = ['all', 'tichu', 'skull_king', 'love_letter', 'mighty'].includes(url.searchParams.get('activityGame'))
      ? url.searchParams.get('activityGame')
      : 'all';
    const data = await getDashboardActivityTopPlayers(activityPeriod, activityGame);
    return json(res, {
      html: renderDashboardActivityTopContent(data.rows, data.period, data.game),
      url: `/tc-backstage/?activity=${encodeURIComponent(data.period)}&activityGame=${encodeURIComponent(data.game)}`,
    });
  }

  // Dashboard home
  if (pathname === '/tc-backstage/' || pathname === '/tc-backstage') {
    const activityPeriod = ['today', 'week', 'month'].includes(url.searchParams.get('activity'))
      ? url.searchParams.get('activity')
      : 'week';
    const activityGame = ['all', 'tichu', 'skull_king', 'love_letter', 'mighty'].includes(url.searchParams.get('activityGame'))
      ? url.searchParams.get('activityGame')
      : 'all';
    const [stats, attStats, pendingDeposits] = await Promise.all([
      getDashboardStats(activityPeriod, activityGame),
      getAttendanceDashboardStats(),
      countPendingBankDepositsAll(),
    ]);
    // Get live data from lobby/wss
    const connectedUsers = wss ? wss.clients.size : 0;
    const allRooms = lobby ? lobby.getRoomList() : [];
    const activeRooms = allRooms.length;
    const gamingRooms = allRooms.filter(r => r.gameInProgress).length;
    const waitingRooms = activeRooms - gamingRooms;
    const totalSpectators = allRooms.reduce((s, r) => s + (r.spectatorCount || 0), 0);

    // Chart data — build last-7 slots anchored on KST today, so the
    // chart's 'today' slot matches the DB's KST-today grouping even when
    // server wall-clock and KST are on different calendar days.
    const nowMs = Date.now();
    const ONE_DAY_MS = 86400000;
    const last7 = [];
    for (let i = 6; i >= 0; i--) {
      last7.push(kstDateKey(new Date(nowMs - i * ONE_DAY_MS)));
    }
    const gamesByDay = {};
    const rankedByDay = {};
    const signupsByDay = {};
    const tichuByDay = {};
    const skByDay = {};
    const llByDay = {};
    const mightyByDay = {};
    for (const d of last7) { gamesByDay[d] = 0; rankedByDay[d] = 0; signupsByDay[d] = 0; tichuByDay[d] = 0; skByDay[d] = 0; llByDay[d] = 0; mightyByDay[d] = 0; }
    for (const r of stats.dailyGames) {
      const d = kstDateKey(r.day);
      gamesByDay[d] = parseInt(r.cnt) || 0;
      rankedByDay[d] = parseInt(r.ranked_cnt) || 0;
      tichuByDay[d] = parseInt(r.tichu_cnt) || 0;
      skByDay[d] = parseInt(r.sk_cnt) || 0;
      llByDay[d] = parseInt(r.ll_cnt) || 0;
      mightyByDay[d] = parseInt(r.mighty_cnt) || 0;
    }
    for (const r of stats.dailySignups) {
      const d = kstDateKey(r.day);
      signupsByDay[d] = parseInt(r.cnt) || 0;
    }
    const chartLabels = last7.map(d => d.slice(5)); // MM-DD
    const chartGames = last7.map(d => gamesByDay[d]);
    const chartTichu = last7.map(d => tichuByDay[d]);
    const chartSK = last7.map(d => skByDay[d]);
    const chartLL = last7.map(d => llByDay[d]);
    const chartMighty = last7.map(d => mightyByDay[d]);
    const chartRanked = last7.map(d => rankedByDay[d]);
    const chartSignups = last7.map(d => signupsByDay[d]);
    const adRewardsByDay = {};
    for (const d of last7) { adRewardsByDay[d] = 0; }
    for (const r of (stats.dailyAdRewards || [])) {
      const d = kstDateKey(r.day);
      adRewardsByDay[d] = parseInt(r.cnt) || 0;
    }
    const chartAdRewards = last7.map(d => adRewardsByDay[d]);
    const maxGames = Math.max(...chartGames, 1);
    const maxSignups = Math.max(...chartSignups, 1);
    const maxAdRewards = Math.max(...chartAdRewards, 1);

    function miniBar(values, max, color, label) {
      return `<div style="display:flex;align-items:flex-end;gap:6px;height:80px;padding:8px 0">
        ${values.map((v, i) => {
          const h = Math.max(v / max * 60, 2);
          return `<div style="display:flex;flex-direction:column;align-items:center;flex:1;gap:2px">
            <span style="font-size:10px;color:#666">${v}</span>
            <div style="width:100%;max-width:28px;height:${h}px;background:${color};border-radius:4px 4px 0 0;transition:height 0.3s"></div>
            <span style="font-size:9px;color:#aaa">${label[i]}</span>
          </div>`;
        }).join('')}
      </div>`;
    }
    function stackedBar(tichuVals, skVals, llVals, mightyVals, max, label) {
      return `<div style="display:flex;align-items:flex-end;gap:6px;height:80px;padding:8px 0">
        ${tichuVals.map((t, i) => {
          const s = skVals[i];
          const l = llVals[i];
          const m = mightyVals[i];
          const total = t + s + l + m;
          const ht = Math.max(t / max * 60, t > 0 ? 2 : 0);
          const hs = Math.max(s / max * 60, s > 0 ? 2 : 0);
          const hl = Math.max(l / max * 60, l > 0 ? 2 : 0);
          const hm = Math.max(m / max * 60, m > 0 ? 2 : 0);
          const hasAbove = s > 0 || l > 0 || m > 0;
          return `<div style="display:flex;flex-direction:column;align-items:center;flex:1;gap:2px">
            <span style="font-size:10px;color:#666">${total}</span>
            <div style="width:100%;max-width:28px;display:flex;flex-direction:column-reverse">
              ${t > 0 ? `<div style="height:${ht}px;background:#6c63ff;border-radius:${hasAbove ? '0' : '4px 4px'} 0 0;transition:height 0.3s" title="티츄 ${t}"></div>` : ''}
              ${s > 0 ? `<div style="height:${hs}px;background:#ff7043;border-radius:${l > 0 || m > 0 ? '0' : '4px 4px'} ${t > 0 ? '0 0' : '0 0'};transition:height 0.3s" title="SK ${s}"></div>` : ''}
              ${l > 0 ? `<div style="height:${hl}px;background:#E91E63;border-radius:${m > 0 ? '0' : '4px 4px'} ${(t > 0 || s > 0) ? '0 0' : '0 0'};transition:height 0.3s" title="LL ${l}"></div>` : ''}
              ${m > 0 ? `<div style="height:${hm}px;background:#1565C0;border-radius:4px 4px ${(t > 0 || s > 0 || l > 0) ? '0 0' : '0 0'};transition:height 0.3s" title="마이티 ${m}"></div>` : ''}
            </div>
            <span style="font-size:9px;color:#aaa">${label[i]}</span>
          </div>`;
        }).join('')}
      </div>`;
    }

    // Gold economy
    const totalGold = parseInt(stats.goldStats?.total_gold) || 0;
    const avgGold = Math.round(parseFloat(stats.goldStats?.avg_gold) || 0);
    const maxGold = parseInt(stats.goldStats?.max_gold) || 0;
    const totalPurchased = parseInt(stats.shopStats?.total_purchased) || 0;
    const uniqueBuyers = parseInt(stats.shopStats?.unique_buyers) || 0;
    const adTotalClaims = parseInt(stats.adRewardStats?.total_claims) || 0;
    const adUniqueUsers = parseInt(stats.adRewardStats?.unique_users) || 0;
    const adTodayClaims = parseInt(stats.adRewardStats?.today_claims) || 0;
    const adTodayUsers = parseInt(stats.adRewardStats?.today_users) || 0;
    const totalLeaves = parseInt(stats.leaveStats?.total_leaves) || 0;
    const problemUsers = parseInt(stats.leaveStats?.problem_users) || 0;
    const reports30d = parseInt(stats.reportStats30d?.total_reports) || 0;
    const uniqueReported30d = parseInt(stats.reportStats30d?.unique_reported) || 0;
    const serverStartedAtText = formatDate(serverStartedAt);
    const activeRatio24h = stats.totalUsers > 0 ? (stats.activeUsers24h / stats.totalUsers) * 100 : 0;
    const rankedShareToday = stats.todayGames > 0 ? (stats.rankedMatchesToday / stats.todayGames) * 100 : 0;
    const avgSpectatorsPerRoom = activeRooms > 0 ? totalSpectators / activeRooms : 0;
    const issueLoad = stats.totalUsers > 0 ? ((stats.pendingInquiries + stats.pendingReports) / stats.totalUsers) * 100 : 0;

    const matchesTable = renderAdminRecentMatchesTable(stats.recentMatches, { compact: true });

    const topPlayersContent = renderDashboardActivityTopContent(
      stats.topPlayers,
      stats.topPlayersPeriod || activityPeriod,
      stats.topPlayersGame || activityGame
    );

    // 지금 누가 붙어 있는지. /tc-backstage/online 의 'connected' 규칙과 같은
    // 것을 대시보드에서도 바로 보여준다 — 방 목록만 있고 사람이 없으면
    // "지금 서버가 어떤 상태인지"의 절반만 보이는 셈이라 다시 넣었다.
    const onlineUsers = [];
    if (wss) {
      wss.clients.forEach((c) => {
        if (!c.nickname) return;
        const room = c.roomId ? allRooms.find((r) => r.id === c.roomId) : null;
        onlineUsers.push({
          nickname: c.nickname,
          platform: c.devicePlatform || null,
          roomName: room ? room.name : null,
          roomId: c.roomId || null,
          where: room ? (room.gameInProgress ? '게임 중' : '대기 중') : '로비',
        });
      });
    }
    onlineUsers.sort((a, b) => (a.where === b.where
      ? a.nickname.localeCompare(b.nickname)
      : (a.where === '게임 중' ? -1 : b.where === '게임 중' ? 1 : a.where.localeCompare(b.where))));
    const onlineTable = onlineUsers.length === 0
      ? '<div class="todo-clear">접속 중인 유저가 없습니다.</div>'
      : `<div class="table-wrap"><table>
          <tr><th>닉네임</th><th>기기</th><th>위치</th><th>상태</th></tr>
          ${onlineUsers.slice(0, 20).map((u) => `<tr>
            <td class="cell-ellipsis" style="max-width:150px"><a href="/tc-backstage/users/${encodeURIComponent(u.nickname)}">${escapeHtml(u.nickname)}</a></td>
            <td style="white-space:nowrap">${platformBadge(u.platform)}</td>
            <td class="cell-ellipsis" style="max-width:170px;font-size:13px">${u.roomName
              ? `<a href="/tc-backstage/rooms/${encodeURIComponent(u.roomId)}">${escapeHtml(u.roomName)}</a>`
              : '<span style="color:#9a958c">로비</span>'}</td>
            <td style="font-size:12px;white-space:nowrap">${u.where === '게임 중'
              ? '<span class="badge badge-resolved">게임 중</span>'
              : u.where === '대기 중'
                ? '<span class="badge badge-pending">대기 중</span>'
                : '<span style="color:#9a958c">로비</span>'}</td>
          </tr>`).join('')}
        </table></div>${onlineUsers.length > 20
          ? `<div class="hint" style="margin-top:8px;font-size:12px;color:#9a958c">외 ${onlineUsers.length - 20}명</div>`
          : ''}`;

    // Active rooms table
    let roomsTable = '';
    if (allRooms.length > 0) {
      roomsTable = `<div class="table-wrap"><table>
        <tr><th>방</th><th>방장</th><th>게임</th><th>인원</th><th>상태</th><th>유형</th><th>관전</th></tr>
        ${allRooms.map(r => `<tr>
          <td><a href="/tc-backstage/rooms/${encodeURIComponent(r.id)}" style="color:var(--orange-deep);text-decoration:none;font-weight:600">${escapeHtml(r.name)}</a></td>
          <td>${escapeHtml(r.hostName)}</td>
          <td>${gameTypeBadge(r.gameType)}</td>
          <td>${r.playerCount}/${r.maxPlayers}</td>
          <td>${r.gameInProgress
            ? '<span class="badge badge-resolved">게임 중</span>'
            : '<span class="badge badge-pending">대기 중</span>'}</td>
          <td>${r.isRanked ? '<span class="badge" style="background:#fff3e0;color:#e65100">랭크</span>' : '일반'}</td>
          <td>${r.spectatorCount || 0}</td>
        </tr>`).join('')}
      </table></div>`;
    } else {
      roomsTable = '<div class="empty">활성 방 없음</div>';
    }

    // 어제 대비, 7일 평균 대비를 같이 붙인다: 숫자 하나만으로는 44가 많은
    // 건지 적은 건지 알 수 없고, 대시보드는 그걸 판단하러 오는 화면이다.
    const gamesToday = chartGames[6];
    const gamesYesterday = chartGames[5];
    const gamesAvg7 = chartGames.reduce((a, b) => a + b, 0) / 7;
    const signupsToday = chartSignups[6];
    const signupsYesterday = chartSignups[5];
    const delta = (now, before, unit = '') => {
      if (before === 0 && now === 0) return '<span class="flat">어제와 같음</span>';
      if (before === 0) return `<span class="up">+${formatNumber(now)}${unit}</span> 어제 0`;
      const diff = now - before;
      const pct = Math.round((diff / before) * 100);
      if (diff === 0) return '<span class="flat">어제와 같음</span>';
      const cls = diff > 0 ? 'up' : 'down';
      const sign = diff > 0 ? '+' : '';
      return `<span class="${cls}">${sign}${formatNumber(diff)}${unit}</span> 어제 대비 ${sign}${pct}%`;
    };
    const kpi = (k, v, unit, d) => `<div class="kpi">
      <div class="k">${k}</div>
      <div class="v">${v}${unit ? `<span class="unit">${unit}</span>` : ''}</div>
      ${d ? `<div class="d">${d}</div>` : ''}
    </div>`;
    const fact = (k, v, warn) => `<div class="fact"><span class="k">${k}</span><span class="v${warn ? ' warn' : ''}">${v}</span></div>`;

    // 처리 대기: 없으면 한 줄로 지나가고, 있을 때만 자리를 차지한다.
    const todos = [
      { n: stats.pendingReports, t: '미처리 신고', href: '/tc-backstage/reports' },
      { n: stats.pendingInquiries, t: '미처리 문의', href: '/tc-backstage/inquiries' },
      { n: pendingDeposits, t: '입금 확인 대기', href: '/tc-backstage/deposits' },
      { n: stats.todayRefundCount || 0, t: '오늘 환불', href: '/tc-backstage/iap-receipts', ic: 'refund' },
    ].filter((t) => t.n > 0);
    const TODO_ICONS = { '/tc-backstage/reports': 'report', '/tc-backstage/inquiries': 'inquiry', '/tc-backstage/deposits': 'bank' };
    const todoHtml = todos.length === 0
      ? `<div class="todo-clear">${themeIcon('shield', 20)}처리할 항목이 없습니다. 깔끔해요!</div>`
      : `<div class="todo-row">${todos.map((t) => `<a class="todo" href="${t.href}">
          <span class="todo-ic">${themeIcon(t.ic || TODO_ICONS[t.href] || 'issue', 24)}</span><span class="n">${formatNumber(t.n)}</span><span class="t">${t.t}</span>
        </a>`).join('')}</div>`;

    // 자주 쓰는 운영 동작으로 바로 가는 타일.
    const QUICK = [
      { href: '/tc-backstage/notices/new', t: '공지 작성', ic: 'megaphone' },
      { href: '/tc-backstage/push', t: '푸시 보내기', ic: 'bell' },
      { href: '/tc-backstage/mail', t: '우편 보내기', ic: 'mail' },
      { href: '/tc-backstage/coupons', t: '쿠폰', ic: 'ticket' },
      { href: '/tc-backstage/missions/grant', t: '토큰 지급', ic: 'token' },
      { href: '/tc-backstage/users', t: '유저 찾기', ic: 'users' },
      { href: '/tc-backstage/maintenance', t: '점검 설정', ic: 'wrench' },
      { href: '/tc-backstage/logs', t: '서버 로그', ic: 'log' },
    ];
    const quickHtml = `<div class="quick-grid">${QUICK.map((q) => `<a class="quick" href="${q.href}">
      <span class="quick-ic">${themeIcon(q.ic, 26)}</span><span class="quick-t">${q.t}</span></a>`).join('')}</div>`;
    const mt = getMaintenanceStatus ? getMaintenanceStatus('ko') : {};
    const statePill = mt && mt.maintenance
      ? '<span class="state-pill bad">점검 중</span>'
      : mt && mt.notice
        ? '<span class="state-pill warn">점검 예고 중</span>'
        : '<span class="state-pill ok">서버 정상</span>';

    // 7일 막대. 게임은 종류별로 쌓고, 그날 값이 0인 종류는 범례에서 흐리게
    // 둬서 "안 쓰는 모드"와 "오늘만 없는 모드"를 구분할 수 있게 한다.
    const GAME_SERIES = [
      { key: 'tichu', label: '티츄', color: '#4f6bd8', vals: chartTichu },
      { key: 'sk', label: '스컬킹', color: '#21455f', vals: chartSK },
      { key: 'll', label: '러브레터', color: '#d9527e', vals: chartLL },
      { key: 'mighty', label: '마이티', color: '#7a6bd0', vals: chartMighty },
    ];
    const spark = (labels, columns, max) => `<div class="spark">
      ${columns.map((col, i) => `<div class="col${i === columns.length - 1 ? ' today' : ''}">
        <span class="n">${col.total}</span>
        <div class="stack" style="height:${Math.max(col.total / max * 62, col.total > 0 ? 3 : 1)}px">
          ${col.parts.map((p) => p.v > 0
            ? `<div style="height:${(p.v / col.total) * 100}%;background:${p.color}" title="${p.label} ${p.v}"></div>`
            : '').join('')}
        </div>
        <span class="x">${labels[i]}</span>
      </div>`).join('')}
    </div>`;
    const gameCols = chartLabels.map((_, i) => ({
      total: chartGames[i],
      parts: GAME_SERIES.map((g) => ({ v: g.vals[i], color: g.color, label: g.label })),
    }));
    const signupCols = chartLabels.map((_, i) => ({
      total: chartSignups[i],
      parts: [{ v: chartSignups[i], color: '#2e7d54', label: '가입' }],
    }));

    const content = `
      ${pageHeader(
        '대시보드',
        `${serverStartedAtText} 기동 · 지금 ${connectedUsers}명 접속 · 활성 방 ${activeRooms}개`,
        `
          <a href="/tc-backstage/stats" class="btn btn-secondary">통계</a>
          <a href="/tc-backstage/users" class="btn btn-primary">유저 관리</a>
        `
      )}

      <div class="dash-hero">
        <img src="/tc-backstage/_a/dragon_full.webp" alt="">
        <div class="dh-text">
          <div class="dh-hello">오늘도 수고 많아요! ${statePill}</div>
          <div class="dh-line">오늘 ${formatNumber(gamesToday)}판 · 신규 가입 ${formatNumber(signupsToday)}명 · 24시간 활성 ${formatNumber(stats.activeUsers24h)}명</div>
        </div>
        ${quickHtml}
      </div>

      <div class="dash-section">
        <div class="dash-head"><h2>처리 대기</h2></div>
        ${todoHtml}
      </div>

      <div class="dash-section">
        <div class="dash-head">
          <h2>오늘</h2>
          <span class="hint">KST 기준 · 어제 하루 전체와 비교</span>
        </div>
        <div class="kpi-row">
          ${kpi('게임', formatNumber(gamesToday), '판', delta(gamesToday, gamesYesterday, '판')
            + ` · 7일 평균 ${gamesAvg7.toFixed(1)}판`)}
          ${kpi('신규 가입', formatNumber(signupsToday), '명', delta(signupsToday, signupsYesterday, '명'))}
          ${kpi('랭크 비중', formatPercent(rankedShareToday), '',
            `${formatNumber(stats.rankedMatchesToday)}판 / 오늘 ${formatNumber(stats.todayGames)}판`)}
          ${kpi('순매출', `₩${formatNumber(stats.todayNetRevenue || 0)}`, '',
            `결제 ${formatNumber(stats.todayPaidCount || 0)}건 · 환불 ${formatNumber(stats.todayRefundCount || 0)}건`)}
          ${kpi('24시간 활성', formatNumber(stats.activeUsers24h), '명',
            `전체 ${formatNumber(stats.totalUsers)}명의 ${formatPercent(activeRatio24h)}`)}
        </div>
      </div>

      <div class="dash-section">
        <div class="dash-head"><h2>최근 7일</h2></div>
        <div class="dash-cols">
          <div>
            <div class="section-label">게임 (${formatNumber(chartGames.reduce((a, b) => a + b, 0))}판)</div>
            ${spark(chartLabels, gameCols, maxGames)}
            <div class="legend">
              ${GAME_SERIES.map((g) => {
                const sum = g.vals.reduce((a, b) => a + b, 0);
                return `<span class="${sum === 0 ? 'zero' : ''}"><i style="background:${g.color}"></i>${g.label} ${formatNumber(sum)}</span>`;
              }).join('')}
            </div>
          </div>
          <div>
            <div class="section-label">신규 가입 (${formatNumber(chartSignups.reduce((a, b) => a + b, 0))}명)</div>
            ${spark(chartLabels, signupCols, maxSignups)}
            <div class="legend">
              <span><i style="background:#2e7d54"></i>가입</span>
              <span class="${chartAdRewards.reduce((a, b) => a + b, 0) === 0 ? 'zero' : ''}">광고 시청 ${formatNumber(chartAdRewards.reduce((a, b) => a + b, 0))}회</span>
            </div>
          </div>
        </div>
      </div>

      <div class="dash-section">
        <div class="dash-head">
          <h2>지금 서버</h2>
          <span class="hint">접속 ${formatNumber(connectedUsers)}명 · 방 ${activeRooms}개(게임 ${gamingRooms} / 대기 ${waitingRooms}) · 관전 ${totalSpectators}명</span>
        </div>
        <div class="dash-cols">
          <div>
            <div class="section-label">접속 중 (${formatNumber(onlineUsers.length)}명)
              <a href="/tc-backstage/online?filter=connected" style="font-weight:600;font-size:12px;color:var(--brand);text-decoration:none;margin-left:6px">전체 보기</a>
            </div>
            ${onlineTable}
          </div>
          <div>
            <div class="section-label">열려 있는 방 (${activeRooms}개)</div>
            ${allRooms.length > 0 ? roomsTable : '<div class="todo-clear">열려 있는 방이 없습니다.</div>'}
          </div>
        </div>
      </div>

      <div class="dash-section">
        <div class="dash-head"><h2>경제와 건강도</h2></div>
        <div class="facts">
          <div>
            ${fact('총 보유 골드', formatNumber(totalGold))}
            ${fact('1인 평균 / 최대', `${formatNumber(avgGold)} / ${formatNumber(maxGold)}`)}
            ${fact('상점 구매', `${formatNumber(totalPurchased)}건 · ${formatNumber(uniqueBuyers)}명`)}
          </div>
          <div>
            ${fact('광고 보상 (오늘)', `${formatNumber(adTodayClaims)}회 · ${formatNumber(adTodayUsers)}명`)}
            ${fact('광고 보상 (누적)', `${formatNumber(adTotalClaims)}회 · ${formatNumber(adUniqueUsers)}명`)}
            ${fact('출석 (오늘)', `${formatNumber(attStats?.todayClaims || 0)}명`)}
          </div>
          <div>
            ${fact('30일 신고', `${formatNumber(reports30d)}건 · 대상 ${formatNumber(uniqueReported30d)}명`, reports30d > 0)}
            ${fact('플레이 이탈', `${formatNumber(totalLeaves)}회`)}
            ${fact('3회 이상 이탈 유저', `${formatNumber(problemUsers)}명`, problemUsers > 0)}
          </div>
        </div>
      </div>

      <div class="dash-section">
        <div class="dash-cols">
          <div id="activity-top-content">
            ${topPlayersContent}
          </div>
          <div>
            <div class="dash-head">
              <h2>최근 매치</h2>
              <a href="/tc-backstage/matches">전체 보기</a>
            </div>
            ${matchesTable}
          </div>
        </div>
      </div>
      <script>
        (() => {
          const root = document.getElementById('activity-top-content');
          if (!root) return;
          root.addEventListener('click', async (event) => {
            const link = event.target.closest('a[data-activity-filter]');
            if (!link) return;
            event.preventDefault();
            const apiHref = link.dataset.apiHref;
            if (!apiHref) {
              window.location.href = link.href;
              return;
            }
            root.style.opacity = '0.55';
            root.style.pointerEvents = 'none';
            try {
              const response = await fetch(apiHref, { headers: { 'Accept': 'application/json' } });
              if (!response.ok) throw new Error('Failed to load activity top players');
              const data = await response.json();
              root.innerHTML = data.html || '';
              if (data.url) window.history.replaceState(null, '', data.url);
            } catch (err) {
              window.location.href = link.href;
            } finally {
              root.style.opacity = '';
              root.style.pointerEvents = '';
            }
          });
        })();
      </script>
    `;
    return html(res, layout('대시보드', content, 'home', pendingDeposits));
  }

  if (pathname === '/tc-backstage/matches' && method === 'GET') {
    const page = parseInt(url.searchParams.get('page') || '1', 10) || 1;
    const limit = 30;
    const data = await getAdminRecentMatches(page, limit);
    const content = `
      ${pageHeader('최근 매치', '대시보드보다 더 길게 최근 종료된 매치를 확인할 수 있습니다.')}
      <div class="card">
        <div class="table-meta">
          <div class="muted">총 ${formatNumber(data.total)}건</div>
          <a href="/tc-backstage/" class="btn btn-secondary">대시보드로</a>
        </div>
        ${renderAdminRecentMatchesTable(data.rows)}
        ${pagination(data.page, data.total, data.limit, '/tc-backstage/matches')}
      </div>
    `;
    return html(res, layout('최근 매치', content, 'home'));
  }

  if (pathname === '/tc-backstage/stats' && method === 'GET') {
    const todayKST = formatDateInput(new Date());
    const oneDayMs = 24 * 60 * 60 * 1000;
    const defaultTo = new Date(`${todayKST}T23:59:59+09:00`);
    const defaultFromValue = formatDateInput(new Date(defaultTo.getTime() - (6 * 24 * 60 * 60 * 1000)));
    const defaultFrom = new Date(`${defaultFromValue}T00:00:00+09:00`);

    const preset = ['today', 'yesterday', 'last7', 'last30'].includes(url.searchParams.get('preset'))
      ? url.searchParams.get('preset')
      : '';
    const fromParam = url.searchParams.get('from');
    const toParam = url.searchParams.get('to');
    const bucket = url.searchParams.get('bucket') === 'hour' ? 'hour' : 'day';
    // 'acquisition' 은 '유저' 탭에 흡수됐다. 지워버리면 그 주소를 북마크해
    // 둔 사람이 엉뚱한 탭을 보게 되므로 이름만 옮겨 받는다. 유입과 재방문은
    // 따로 볼 수 있는 숫자가 아니다 — 가입이 늘어도 다음 날 아무도 안 오면
    // 늘어난 게 아니다.
    const TAB_ALIASES = { acquisition: 'users' };
    const rawTab = url.searchParams.get('tab') || '';
    const askedTab = TAB_ALIASES[rawTab] || rawTab;
    const statTab = ['users', 'games', 'missions', 'economy', 'shop', 'payment', 'attendance']
      .includes(askedTab) ? askedTab : 'users';
    const platform = ['ios', 'android'].includes((url.searchParams.get('platform') || '').toLowerCase())
      ? (url.searchParams.get('platform') || '').toLowerCase()
      : '';
    let from = fromParam ? new Date(`${fromParam}T00:00:00+09:00`) : defaultFrom;
    let to = toParam ? new Date(`${toParam}T23:59:59+09:00`) : defaultTo;
    if (preset === 'today') {
      from = new Date(`${todayKST}T00:00:00+09:00`);
      to = new Date(`${todayKST}T23:59:59+09:00`);
    } else if (preset === 'yesterday') {
      const yesterday = formatDateInput(new Date(new Date(`${todayKST}T12:00:00+09:00`).getTime() - oneDayMs));
      from = new Date(`${yesterday}T00:00:00+09:00`);
      to = new Date(`${yesterday}T23:59:59+09:00`);
    } else if (preset === 'last7') {
      const from7 = formatDateInput(new Date(defaultTo.getTime() - (6 * oneDayMs)));
      from = new Date(`${from7}T00:00:00+09:00`);
      to = defaultTo;
    } else if (preset === 'last30') {
      const from30 = formatDateInput(new Date(defaultTo.getTime() - (29 * oneDayMs)));
      from = new Date(`${from30}T00:00:00+09:00`);
      to = defaultTo;
    }

    const prevTo = new Date(from.getTime() - 1);
    const prevFrom = new Date(prevTo.getTime() - (to.getTime() - from.getTime()));
    // Current-period stats, previous-period stats, and attendance breakdown are
    // independent aggregates — fetch in parallel so page latency is the slowest
    // one, not their sum.
    const [stats, prevStats, attBreakdown] = await Promise.all([
      getDetailedAdminStats(from.toISOString(), to.toISOString(), bucket, { platform }),
      getDetailedAdminStats(prevFrom.toISOString(), prevTo.toISOString(), bucket, { platform }),
      getAttendanceBreakdown(from.toISOString(), to.toISOString()),
    ]);

    // 유저 탭과 미션 탭의 집계는 보고 있을 때만 돌린다.
    //
    // 리텐션 쪽은 활동 기록 전체를 UNION 으로 훑으므로 이 화면에서 가장
    // 무거운 질의다. 다른 탭을 볼 때도 같이 돌리면 게임 탭 한 번 여는 데
    // 그 비용을 내게 된다.
    const isUsersTab = statTab === 'users';
    const isMissionsTab = statTab === 'missions';
    const [userSum, prevUserSum, activeSeries, cohorts, visitFreq, hourly, stickyUsers,
      acqBreakdown, exactSince] = isUsersTab
      ? await Promise.all([
        getActiveUserSummary(from.toISOString(), to.toISOString()),
        getActiveUserSummary(prevFrom.toISOString(), prevTo.toISOString()),
        getActiveUsersSeries(from.toISOString(), to.toISOString()),
        getRetentionCohorts(from.toISOString(), to.toISOString()),
        getVisitFrequency(from.toISOString(), to.toISOString()),
        getHourlyActivity(from.toISOString(), to.toISOString()),
        getStickyUsers(from.toISOString(), to.toISOString(), 20),
        getAcquisitionBreakdown(from.toISOString(), to.toISOString()),
        getDailyActiveSince(),
      ])
      : [{}, {}, [], [], {}, [], [], [], {}];
    // 이전 같은 길이의 기간도 함께. 미션은 "완료율이 나아지고 있나"가
    // 절대 개수보다 중요한데, 비교 대상이 없으면 그 질문에 답할 수 없다.
    const [missionStats, prevMissionStats] = isMissionsTab
      ? await Promise.all([
        missions.adminStats(from.toISOString(), to.toISOString()),
        missions.adminStats(prevFrom.toISOString(), prevTo.toISOString()),
      ])
      : [null, null];
    const summary = stats.summary || {};
    const prevSummary = prevStats.summary || {};
    const gameSeries = stats.gameSeries || [];
    const signupSeries = stats.signupSeries || [];
    const goldSeries = stats.goldSeries || [];
    const shopSalesSeries = stats.shopSalesSeries || [];
    const topShopItems = stats.topShopItems || [];
    const iap = stats.iapSummary || { byPlatform: { ios: {}, android: {} }, total: {}, feeRates: { ios: 0.15, android: 0.15 } };
    const iapIos = iap.byPlatform.ios || {};
    const iapAos = iap.byPlatform.android || {};
    const iapTot = iap.total || {};
    const iapSeries = stats.iapSeries || [];
    const attSeries = stats.attendanceSeries || [];
    const attSum = stats.attendanceSummary || {};
    const prevIapTot = ((prevStats.iapSummary || {}).total) || {};
    const prevAttSum = prevStats.attendanceSummary || {};
    const attWeekly = attBreakdown.weekly || [];
    const attMonthly = attBreakdown.monthly || [];
    const attTopUsers = attBreakdown.topUsers || [];
    const won = (n) => `₩${formatNumber(Math.round(Number(n) || 0))}`;
    const pct = (r) => `${Math.round((Number(r) || 0) * 100)}%`;
    const fromValue = formatDateInput(from);
    const toValue = formatDateInput(to);
    const platformLabel = platform === 'ios' ? 'iOS' : platform === 'android' ? 'AOS' : '전체';
    const bucketCount = Math.max(
      gameSeries.length,
      signupSeries.length,
      goldSeries.length,
      shopSalesSeries.length,
      1
    );
    const topGameEntries = [
      { key: 'tichu', label: '티츄', value: Number(summary.tichuGames || 0) },
      { key: 'skull', label: '스컬킹', value: Number(summary.skullGames || 0) },
      { key: 'love', label: '러브레터', value: Number(summary.llGames || 0) },
      { key: 'mighty', label: '마이티', value: Number(summary.mightyGames || 0) },
    ].sort((a, b) => b.value - a.value);
    const dominantGame = topGameEntries[0];
    const peakGameRow = [...gameSeries].sort((a, b) => Number(b.total_cnt || 0) - Number(a.total_cnt || 0))[0];
    const peakSignupRow = [...signupSeries].sort((a, b) => Number(b.total_cnt || 0) - Number(a.total_cnt || 0))[0];
    const peakEarnRow = [...goldSeries].sort((a, b) => Number(b.earned || 0) - Number(a.earned || 0))[0];
    const peakSpendRow = [...goldSeries].sort((a, b) => Number(b.spent || 0) - Number(a.spent || 0))[0];
    const peakShopRow = [...shopSalesSeries].sort((a, b) => Number(b.purchase_count || 0) - Number(a.purchase_count || 0))[0];
    const positiveNetBuckets = goldSeries.filter((row) => Number(row.net || 0) > 0).length;
    const iosShare = Number(summary.totalSignups || 0) > 0 ? (Number(summary.iosSignups || 0) * 100 / Number(summary.totalSignups || 0)) : 0;
    const aosShare = Number(summary.totalSignups || 0) > 0 ? (Number(summary.androidSignups || 0) * 100 / Number(summary.totalSignups || 0)) : 0;
    const avgGamesPerBucket = Number(summary.totalGames || 0) / bucketCount;
    const avgSignupsPerBucket = Number(summary.totalSignups || 0) / Math.max(signupSeries.length, 1);
    const avgNetPerBucket = Number(summary.goldNet || 0) / Math.max(goldSeries.length, 1);
    const avgPurchaseValue = Number(summary.shopPurchases || 0) > 0 ? (Number(summary.shopGoldSpent || 0) / Number(summary.shopPurchases || 0)) : 0;
    const purchasePerBuyer = Number(summary.shopBuyers || 0) > 0 ? (Number(summary.shopPurchases || 0) / Number(summary.shopBuyers || 0)) : 0;
    const signupPerGame = Number(summary.totalGames || 0) > 0 ? (Number(summary.totalSignups || 0) / Number(summary.totalGames || 0)) : 0;
    const rankedShare = Number(summary.totalGames || 0) > 0 ? (Number(summary.rankedGames || 0) * 100 / Number(summary.totalGames || 0)) : 0;
    const mightyShare = Number(summary.totalGames || 0) > 0 ? (Number(summary.mightyGames || 0) * 100 / Number(summary.totalGames || 0)) : 0;
    const shopBuyerConversion = Number(summary.totalSignups || 0) > 0 ? (Number(summary.shopBuyers || 0) * 100 / Number(summary.totalSignups || 0)) : 0;

    const statsTabParams = new URLSearchParams();
    statsTabParams.set('from', fromValue);
    statsTabParams.set('to', toValue);
    statsTabParams.set('bucket', bucket);
    if (preset) statsTabParams.set('preset', preset);
    if (platform) statsTabParams.set('platform', platform);
    const buildStatsTabLink = (tabKey) => {
      const params = new URLSearchParams(statsTabParams);
      params.set('tab', tabKey);
      return `/tc-backstage/stats?${params.toString()}`;
    };
    const buildStatsLink = (overrides = {}) => {
      const params = new URLSearchParams(statsTabParams);
      Object.entries(overrides).forEach(([key, value]) => {
        if (value === null || value === undefined || value === '') params.delete(key);
        else params.set(key, value);
      });
      return `/tc-backstage/stats?${params.toString()}`;
    };
    const statTabs = [
      { key: 'users', label: '유저', desc: '유입·재방문·접속 시간대' },
      { key: 'games', label: '게임', desc: '볼륨·비중·피크' },
      { key: 'missions', label: '미션·토큰', desc: '난이도·토큰경제·참여' },
      { key: 'economy', label: '골드', desc: '획득·소모·순변동' },
      { key: 'shop', label: '상점', desc: '판매·구매자·베스트셀러' },
      { key: 'payment', label: '결제', desc: 'IAP 매출·환불·정산추정' },
      { key: 'attendance', label: '출석', desc: '출석·7일차 완주·지급골드' },
    ];
    const presetLinks = [
      { key: 'today', label: '오늘' },
      { key: 'yesterday', label: '어제' },
      { key: 'last7', label: '최근 7일' },
      { key: 'last30', label: '최근 30일' },
    ];
    // Only what the numbers above do NOT already say. A card that restates the
    // delta badge ("+526% 증가했습니다") is a second copy of the same fact, and
    // the rail shows it with the previous value attached.
    // 경고에는 수치를 함께 적는다. "골드 소모 급증 / 상점과 경제 탭을 같이
    // 점검해보세요"만 있으면 얼마나 늘었는지 보려고 결국 다른 탭을 열어야 하고,
    // 그러면 경고가 일을 하나도 덜어주지 못한다.
    const warningCards = [];
    const swing = (cur, prev) => ((Number(cur || 0) - Number(prev || 0)) / Number(prev || 1)) * 100;
    const movedBy = (cur, prev, unit) =>
      `${formatNumber(Number(prev || 0))}${unit} → ${formatNumber(Number(cur || 0))}${unit}`;
    if (Number(prevSummary.totalGames || 0) > 0) {
      const d = swing(summary.totalGames, prevSummary.totalGames);
      if (d <= -20) warningCards.push({
        tone: 'danger',
        title: `게임량 ${Math.abs(Math.round(d))}% 감소`,
        desc: `${movedBy(summary.totalGames, prevSummary.totalGames, '판')} · 이전 같은 길이의 기간과 비교`,
      });
    }
    if (Number(prevSummary.totalSignups || 0) > 0) {
      const d = swing(summary.totalSignups, prevSummary.totalSignups);
      if (d <= -20) warningCards.push({
        tone: 'warning',
        title: `신규 가입 ${Math.abs(Math.round(d))}% 감소`,
        desc: `${movedBy(summary.totalSignups, prevSummary.totalSignups, '명')} · 유저 탭에서 유입 경로와 재방문을 함께 확인`,
      });
    }
    if (Number(prevSummary.goldSpent || 0) > 0) {
      const d = swing(summary.goldSpent, prevSummary.goldSpent);
      if (d >= 25) warningCards.push({
        tone: 'warning',
        title: `골드 소모 ${Math.round(d)}% 증가`,
        desc: `${movedBy(summary.goldSpent, prevSummary.goldSpent, 'G')} · 상점 탭에서 무엇이 팔렸는지 확인`,
      });
    }
    // (Per-tab KPIs now render via heroKpis/heroRail; the legacy stickyFavorites
    // and global summaryCards strips were removed in the dashboard redesign.)
    const statActions = {
      games: [
        { label: '최근 매치 보기', href: '/tc-backstage/matches' },
        { label: '실시간 방 보기', href: '/tc-backstage/' },
      ],
      users: [
        { label: '신규 유저 보기', href: '/tc-backstage/users?sort=joined_desc' },
        { label: '지금 접속자', href: '/tc-backstage/online' },
        { label: '전체 유저 보기', href: '/tc-backstage/users' },
      ],
      missions: [
        { label: '미션 현황', href: '/tc-backstage/missions' },
        { label: '미션 관리', href: '/tc-backstage/missions/manage' },
        { label: '토큰 상점', href: '/tc-backstage/missions/shop' },
        { label: '토큰 장부', href: '/tc-backstage/missions/ledger' },
      ],
      economy: [
        { label: '골드 많은 유저', href: '/tc-backstage/users?sort=gold_desc' },
        { label: '이탈 많은 유저', href: '/tc-backstage/users?sort=leaves_desc' },
        { label: '신고 많은 유저', href: '/tc-backstage/users?sort=reports_desc' },
      ],
      shop: [
        { label: '상점 관리', href: '/tc-backstage/shop' },
        { label: '유저 목록 보기', href: '/tc-backstage/users' },
      ],
      payment: [
        { label: '결제내역', href: '/tc-backstage/iap-receipts' },
        { label: '검증로그', href: '/tc-backstage/iap-attempts' },
        { label: '골드상품 관리', href: '/tc-backstage/gold-products' },
      ],
      attendance: [
        { label: '출석 로그', href: '/tc-backstage/attendance' },
        { label: '오늘 출석', href: '/tc-backstage/attendance' },
      ],
      'gold-products': [
        { label: '골드상품 관리', href: '/tc-backstage/gold-products' },
        { label: '상점 관리', href: '/tc-backstage/shop' },
      ],
      'iap-receipts': [
        { label: '결제내역', href: '/tc-backstage/iap-receipts' },
        { label: '검증로그', href: '/tc-backstage/iap-attempts' },
      ],
      'iap-attempts': [
        { label: '검증로그', href: '/tc-backstage/iap-attempts' },
        { label: '결제내역', href: '/tc-backstage/iap-receipts' },
      ],
      'iap-refund-issues': [
        { label: '환불문제', href: '/tc-backstage/iap-refund-issues' },
        { label: '결제내역', href: '/tc-backstage/iap-receipts' },
      ],
    };

    // A column of numbers doesn't show shape. The bar is drawn from the same
    // number it labels, scaled to the biggest value in that column, so the peak
    // row is findable without reading every cell.
    const barCell = (value, max, color = '#0f6c5c', text = null) => {
      const n = Number(value) || 0;
      const pctW = max > 0 ? Math.max(2, Math.round((Math.abs(n) / max) * 100)) : 0;
      return `<td>
        <div style="font-weight:700">${text !== null ? text : formatNumber(n)}</div>
        <div style="height:4px;border-radius:999px;background:#ece6dc;margin-top:5px;overflow:hidden">
          <div style="height:100%;width:${pctW}%;background:${color};border-radius:inherit"></div>
        </div>
      </td>`;
    };
    const maxOf = (rows, key) => rows.reduce((m, r) => Math.max(m, Math.abs(Number(r[key]) || 0)), 0);

    const gameTable = gameSeries.length > 0
      ? `<div class="table-wrap"><table>
          <tr><th>${bucket === 'hour' ? '시간대' : '날짜'}</th><th>전체</th><th>티추</th><th>스컬킹</th><th>러브레터</th><th>마이티</th><th>랭크전</th></tr>
          ${gameSeries.map(row => `<tr>
            <td style="white-space:nowrap">${formatBucket(row.bucket_time, bucket)}</td>
            ${barCell(row.total_cnt, maxOf(gameSeries, 'total_cnt'))}
            <td>${row.tichu_cnt}</td>
            <td>${row.skull_cnt}</td>
            <td>${row.ll_cnt}</td>
            <td>${row.mighty_cnt}</td>
            <td>${row.ranked_cnt}</td>
          </tr>`).join('')}
        </table></div>`
      : '<div class="empty">게임 데이터가 없습니다</div>';

    const goldTable = goldSeries.length > 0
      ? `<div class="table-wrap"><table>
          <tr><th>${bucket === 'hour' ? '시간대' : '날짜'}</th><th>획득</th><th>소모</th><th>순변동</th></tr>
          ${goldSeries.map(row => `<tr>
            <td style="white-space:nowrap">${formatBucket(row.bucket_time, bucket)}</td>
            ${barCell(row.earned, maxOf(goldSeries, 'earned'), '#2e8b57')}
            ${barCell(row.spent, maxOf(goldSeries, 'spent'), '#c0563f')}
            <td style="font-weight:700">${row.net}</td>
          </tr>`).join('')}
        </table></div>`
      : '<div class="empty">골드 데이터가 없습니다</div>';

    const shopSalesTable = shopSalesSeries.length > 0
      ? `<div class="table-wrap"><table>
          <tr><th>${bucket === 'hour' ? '시간대' : '날짜'}</th><th>판매 수</th><th>구매자</th><th>지출 골드</th></tr>
          ${shopSalesSeries.map(row => `<tr>
            <td style="white-space:nowrap">${formatBucket(row.bucket_time, bucket)}</td>
            ${barCell(row.purchase_count, maxOf(shopSalesSeries, 'purchase_count'), '#d88c38')}
            <td>${formatNumber(row.buyer_count)}</td>
            <td style="color:#b35b19;font-weight:700">${formatNumber(row.gold_spent)}</td>
          </tr>`).join('')}
        </table></div>`
      : '<div class="empty">상점 판매 데이터가 없습니다</div>';

    const signupTable = signupSeries.length > 0
      ? `<div class="table-wrap"><table>
          <tr><th>${bucket === 'hour' ? '시간대' : '날짜'}</th><th>전체 가입</th><th>iOS</th><th>AOS</th></tr>
          ${signupSeries.map(row => `<tr>
            <td style="white-space:nowrap">${formatBucket(row.bucket_time, bucket)}</td>
            ${barCell(row.total_cnt, maxOf(signupSeries, 'total_cnt'), '#5f62d6')}
            <td>${formatNumber(row.ios_cnt)}</td>
            <td>${formatNumber(row.android_cnt)}</td>
          </tr>`).join('')}
        </table></div>`
      : '<div class="empty">가입 데이터가 없습니다</div>';

    const topShopItemsTable = topShopItems.length > 0
      ? `<div class="table-wrap"><table>
          <tr><th>아이템</th><th>분류</th><th>판매 수</th><th>구매자</th><th>지출 골드</th><th>최근 판매</th></tr>
          ${topShopItems.map(item => `<tr>
            <td>
              <div style="font-weight:700">${escapeHtml(item.item_name)}</div>
              <div class="muted mono" style="font-size:11px">${escapeHtml(item.item_key)}</div>
            </td>
            <td>${escapeHtml(item.category || '-')}</td>
            <td style="font-weight:700">${formatNumber(item.purchase_count)}</td>
            <td>${formatNumber(item.buyer_count)}</td>
            <td style="color:#b35b19;font-weight:700">${formatNumber(item.gold_spent)}</td>
            <td style="font-size:12px;color:#888">${formatDate(item.last_sold_at)}</td>
          </tr>`).join('')}
        </table></div>`
      : '<div class="empty">팔린 아이템이 없습니다</div>';

    // Prepare chart data as JSON. bucket_time arrives as a timestamptz at
    // the KST bucket boundary; format its components in Asia/Seoul via Intl
    // so labels stay correct regardless of the server process timezone.
    const _kstChartFmt = new Intl.DateTimeFormat('en-GB', {
      timeZone: 'Asia/Seoul',
      year: 'numeric', month: '2-digit', day: '2-digit',
      hour: '2-digit', minute: '2-digit', hour12: false,
    });
    const formatBucketLabel = (raw) => {
      const dt = new Date(raw);
      if (Number.isNaN(dt.getTime())) return '';
      const parts = Object.fromEntries(_kstChartFmt.formatToParts(dt).map((p) => [p.type, p.value]));
      const mm = parts.month;
      const dd = parts.day;
      const hh = parts.hour === '24' ? '00' : parts.hour;
      return bucket === 'hour' ? `${mm}/${dd} ${hh}시` : `${mm}/${dd}`;
    };
    const gameChartLabels = gameSeries.map((r) => formatBucketLabel(r.bucket_time));
    const gameChartTichu = gameSeries.map(r => parseInt(r.tichu_cnt) || 0);
    const gameChartSK = gameSeries.map(r => parseInt(r.skull_cnt) || 0);
    const gameChartLL = gameSeries.map(r => parseInt(r.ll_cnt) || 0);
    const gameChartMighty = gameSeries.map(r => parseInt(r.mighty_cnt) || 0);
    const gameChartRanked = gameSeries.map(r => parseInt(r.ranked_cnt) || 0);
    const gameChartTotal = gameSeries.map(r => parseInt(r.total_cnt) || 0);
    const gameBucketTimes = gameSeries.map(r => r.bucket_time);

    const signupChartLabels = signupSeries.map((r) => formatBucketLabel(r.bucket_time));
    const signupChartIOS = signupSeries.map(r => parseInt(r.ios_cnt) || 0);
    const signupChartAOS = signupSeries.map(r => parseInt(r.android_cnt) || 0);
    const signupChartTotal = signupSeries.map(r => parseInt(r.total_cnt) || 0);
    const signupBucketTimes = signupSeries.map(r => r.bucket_time);

    const goldChartLabels = goldSeries.map((r) => formatBucketLabel(r.bucket_time));
    const goldChartEarned = goldSeries.map(r => parseInt(r.earned) || 0);
    const goldChartSpent = goldSeries.map(r => parseInt(r.spent) || 0);
    const goldChartNet = goldSeries.map(r => parseInt(r.net) || 0);
    const goldBucketTimes = goldSeries.map(r => r.bucket_time);

    const iapChartLabels = iapSeries.map((r) => formatBucketLabel(r.bucket_time));
    const iapChartGross = iapSeries.map((r) => Math.round(Number(r.gross) || 0));
    const iapChartNet = iapSeries.map((r) => Math.round(Number(r.net) || 0));
    const iapChartRefund = iapSeries.map((r) => Math.round(Number(r.refundAmount) || 0));
    const iapBucketTimes = iapSeries.map((r) => r.bucket_time);

    const attChartLabels = attSeries.map((r) => formatBucketLabel(r.bucket_time));
    const attChartUsers = attSeries.map((r) => parseInt(r.unique_claims, 10) || 0);
    const attChartFinales = attSeries.map((r) => parseInt(r.finales, 10) || 0);
    const attChartGold = attSeries.map((r) => parseInt(r.gold, 10) || 0);
    const attBucketTimes = attSeries.map((r) => r.bucket_time);

    // 미션 집계를 빈 모양으로 정규화해 둔다. 미션 탭이 아닐 때는 질의를
    // 돌리지 않으므로 null 이고, 차트 데이터가 이걸 먼저 읽는다.
    const ms = missionStats || {
      missions: [], daily: [], tokenDaily: [], tokenByReason: [],
      tokenHolders: {}, streaks: {}, rerolls: [], engagement: {},
    };
    const msEng = ms.engagement || {};
    const msHold = ms.tokenHolders || {};
    const msStreak = ms.streaks || {};

    // 유저 탭과 미션 탭의 차트 데이터.
    //
    // 날짜 라벨을 formatBucketLabel 로 만들지 않는 이유: 이쪽 series 는
    // bucket_time(타임스탬프)이 아니라 이미 KST 로 끊긴 DATE 다. 타임스탬프로
    // 가정해 다시 변환하면 하루씩 밀린다.
    const kstDayLabel = (raw) => {
      const v = formatDateInput(new Date(raw));
      return v ? v.slice(5).replace('-', '/') : '';
    };
    const activeChartLabels = activeSeries.map((r) => kstDayLabel(r.kst_day));
    const activeChartDau = activeSeries.map((r) => parseInt(r.dau, 10) || 0);
    const activeChartNew = activeSeries.map((r) => parseInt(r.new_users, 10) || 0);
    const activeChartReturning = activeSeries.map((r) => parseInt(r.returning_users, 10) || 0);

    // 미션 차트는 미션 발행일과 토큰 거래일이 서로 다른 집합이라, 두 series 를
    // 날짜로 맞춰 한 축에 올린다. 안 맞추면 막대와 선이 서로 다른 날짜를
    // 가리키면서 "완료가 늘었는데 토큰은 줄었다"는 없는 사실이 보인다.
    // 날짜를 키로 쓸 때는 YYYY-MM-DD 로 만든다.
    //
    // String(Date) 는 "Sat Oct 17 2026 …" 이고, 그걸 기본 비교자로 정렬하면
    // 요일 약어순(Fri → Mon → Sat → Sun …)이 된다. 날짜가 뒤섞인 x축은
    // "완료가 늘었는데 토큰은 줄었다"는 없는 사실을 보여준다.
    //
    // pg 는 DATE(oid 1082)에 파서 지정이 없어 Date 객체를 돌려준다 — 이
    // 모듈이 바꿔 둔 파서는 TIMESTAMP(1114) 뿐이다.
    const dayKey = (raw) => formatDateInput(new Date(raw));
    const msDays = [...new Set([
      ...ms.daily.map((r) => dayKey(r.kst_day)),
      ...ms.tokenDaily.map((r) => dayKey(r.kst_day)),
    ])].filter(Boolean).sort();
    const msDailyBy = new Map(ms.daily.map((r) => [dayKey(r.kst_day), r]));
    const msTokenBy = new Map(ms.tokenDaily.map((r) => [dayKey(r.kst_day), r]));
    const missionChartLabels = msDays.map((d) => kstDayLabel(d));
    const missionChartPicked = msDays.map((d) => parseInt((msDailyBy.get(d) || {}).picked, 10) || 0);
    const missionChartDone = msDays.map((d) => parseInt((msDailyBy.get(d) || {}).done, 10) || 0);
    const missionChartTokensIssued = msDays.map((d) => parseInt((msTokenBy.get(d) || {}).issued, 10) || 0);
    const missionChartTokensSpent = msDays.map((d) => parseInt((msTokenBy.get(d) || {}).spent, 10) || 0);

    const shopChartLabels = shopSalesSeries.map((r) => formatBucketLabel(r.bucket_time));
    const shopChartPurchases = shopSalesSeries.map(r => parseInt(r.purchase_count) || 0);
    const shopChartBuyers = shopSalesSeries.map(r => parseInt(r.buyer_count) || 0);
    const shopChartGoldSpent = shopSalesSeries.map(r => parseInt(r.gold_spent) || 0);
    const shopBucketTimes = shopSalesSeries.map(r => r.bucket_time);

    const gamesTabContent = `
      ${summaryStrip([
        { label: '랭크 비중', value: formatPercent(rankedShare, 1), meta: `${formatNumber(summary.rankedGames || 0)}판` },
        { label: '주력 게임', value: escapeHtml(dominantGame?.label || '-'), meta: dominantGame ? `${formatNumber(dominantGame.value)}판` : '데이터 없음' },
        { label: '평균 게임량', value: avgGamesPerBucket.toFixed(1), meta: bucket === 'hour' ? '시간대당 평균' : '일자당 평균' },
        { label: '마이티 비중', value: formatPercent(mightyShare, 1), meta: `${formatNumber(summary.mightyGames || 0)}판` },
        { label: '피크 구간', value: peakGameRow ? formatBucket(peakGameRow.bucket_time, bucket) : '-', meta: peakGameRow ? `${formatNumber(peakGameRow.total_cnt)}판` : '데이터 없음' },
      ])}
      <div class="card-actions">
        ${(statActions.games || []).map((action) => `<a href="${action.href}" class="btn btn-secondary">${escapeHtml(action.label)}</a>`).join('')}
      </div>
      <details class="chart-foldout" open>
        <summary>게임량 추이</summary>
        <div class="card-body"><div style="position:relative;height:300px"><canvas id="gameChart"></canvas></div></div>
      </details>
      <div class="card">
        <h3>게임량 상세</h3>
        ${gameTable}
      </div>
    `;

    // ── 유저 탭 ───────────────────────────────────────────────────────
    //
    // 가입(유입)과 재방문을 한 화면에 둔다. 가입이 늘어도 다음 날 아무도
    // 돌아오지 않으면 늘어난 게 아니고, 그 두 숫자는 나란히 놓고서야
    // 그 사실이 보인다.
    const pctOf = (n, d) => (Number(d || 0) > 0 ? (Number(n || 0) / Number(d)) * 100 : null);
    const pctText = (n, d, digits = 1) => {
      const v = pctOf(n, d);
      return v === null ? '-' : formatPercent(v, digits);
    };

    // 정확한 기록이 시작된 경계선.
    //
    // 이걸 적지 않으면 tc_daily_active 가 생긴 날 DAU 가 껑충 뛴 것을 유입이
    // 늘어난 것으로 읽는다. 늘어난 건 집계 범위다.
    const exactFrom = exactSince && exactSince.since ? new Date(exactSince.since) : null;
    const isApprox = (day) => !exactFrom || new Date(day) < exactFrom;
    const approxNote = exactFrom
      ? `${formatDateInput(exactFrom)} 부터는 접속 기록을 직접 남기므로 정확합니다.
         그 이전 날짜는 <b>게임·골드·미션 기록으로 어림한 값</b>이라 실제보다 낮습니다 —
         들어와서 아무 것도 하지 않은 사람은 어느 로그에도 남지 않기 때문입니다.`
      : `아직 접속 기록이 쌓이지 않았습니다. 지금 보이는 숫자는 모두
         <b>게임·골드·미션 기록으로 어림한 값</b>이라 실제보다 낮습니다.`;

    const activeTable = activeSeries.length > 0
      ? `<div class="table-wrap"><table>
          <tr><th>날짜</th><th>활동 유저</th><th>신규</th><th>재방문</th><th>재방문 비중</th><th>접속 횟수</th></tr>
          ${activeSeries.map((row) => `<tr>
            <td style="white-space:nowrap">${escapeHtml(formatDateInput(new Date(row.kst_day)))}
              ${isApprox(row.kst_day) ? '<span class="badge" style="background:#f5f5f5;color:#999;margin-left:4px">어림</span>' : ''}</td>
            ${barCell(row.dau, maxOf(activeSeries, 'dau'), '#2f6fd0')}
            <td style="color:#2e8b57;font-weight:700">${formatNumber(row.new_users)}</td>
            <td>${formatNumber(row.returning_users)}</td>
            <td>${pctText(row.returning_users, row.dau)}</td>
            <td style="color:#888">${Number(row.sessions) > 0 ? formatNumber(row.sessions) : '-'}</td>
          </tr>`).join('')}
        </table></div>`
      : '<div class="empty">활동 기록이 없습니다</div>';

    // 리텐션 표. 가로가 경과일(D1/D7/D30), 세로가 가입일이다.
    //
    // 아직 그 날짜가 오지 않은 칸은 비워 둔다. 0% 로 채우면 최근 코호트가
    // 전부 실패한 것처럼 보이고, 그게 리텐션 표를 못 믿게 만드는 가장 흔한
    // 이유다.
    const retCell = (n, size) => {
      if (n === null) return '<td style="color:#ccc">아직</td>';
      const v = pctOf(n, size);
      const color = v === null ? '#999' : v >= 40 ? '#2e8b57' : v >= 20 ? '#b35b19' : '#c0563f';
      return `<td><span style="font-weight:700;color:${color}">${v === null ? '-' : formatPercent(v, 0)}</span>
        <span style="font-size:11px;color:#aaa"> ${formatNumber(n)}명</span></td>`;
    };
    const cohortTable = cohorts.length > 0
      ? `<div class="table-wrap"><table>
          <tr><th>가입일</th><th>가입</th><th>D+1</th><th>D+7</th><th>D+30</th>
              <th>1주 안</th><th>1~4주</th></tr>
          ${cohorts.map((c) => `<tr>
            <td style="white-space:nowrap">${escapeHtml(formatDateInput(new Date(c.joinDay)))}</td>
            <td style="font-weight:700">${formatNumber(c.cohortSize)}</td>
            ${retCell(c.d1, c.cohortSize)}
            ${retCell(c.d7, c.cohortSize)}
            ${retCell(c.d30, c.cohortSize)}
            ${retCell(c.w1, c.cohortSize)}
            ${retCell(c.w2, c.cohortSize)}
          </tr>`).join('')}
        </table></div>`
      : '<div class="empty">이 기간에 가입한 유저가 없습니다</div>';

    // 코호트 전체를 합친 값. 코호트가 작으면 하루치는 요동이 심해서
    // 한 줄씩 보면 아무 말도 할 수 없다.
    const cohortTotals = cohorts.reduce((a, c) => ({
      size: a.size + c.cohortSize,
      d1size: a.d1size + (c.d1 === null ? 0 : c.cohortSize),
      d1: a.d1 + (c.d1 || 0),
      d7size: a.d7size + (c.d7 === null ? 0 : c.cohortSize),
      d7: a.d7 + (c.d7 || 0),
      w1size: a.w1size + (c.w1 === null ? 0 : c.cohortSize),
      w1: a.w1 + (c.w1 || 0),
    }), { size: 0, d1size: 0, d1: 0, d7size: 0, d7: 0, w1size: 0, w1: 0 });

    // 접속 빈도 분포. 평균이 아니라 분포로 보는 이유는, 매일 오는 소수와
    // 한 번 보고 사라진 다수가 섞이면 가운데 값에 해당하는 사람이 아무도
    // 없기 때문이다.
    const freqRows = [
      { label: '1일만', n: Number(visitFreq.d1 || 0), color: '#c0563f' },
      { label: '2~3일', n: Number(visitFreq.d2_3 || 0), color: '#d88c38' },
      { label: '4~7일', n: Number(visitFreq.d4_7 || 0), color: '#b3a429' },
      { label: '8~14일', n: Number(visitFreq.d8_14 || 0), color: '#4f9a53' },
      { label: '15일 이상', n: Number(visitFreq.d15 || 0), color: '#2e8b57' },
    ];
    const freqUsers = Number(visitFreq.users || 0);
    const freqTable = freqUsers > 0
      ? `<div class="table-wrap"><table>
          <tr><th>기간 내 접속일수</th><th>유저</th><th>비중</th></tr>
          ${freqRows.map((f) => `<tr>
            <td>${f.label}</td>
            ${barCell(f.n, maxOf(freqRows, 'n'), f.color)}
            <td>${pctText(f.n, freqUsers)}</td>
          </tr>`).join('')}
        </table></div>`
      : '<div class="empty">활동 기록이 없습니다</div>';

    // 시간대 × 요일 히트맵.
    //
    // 비트마스크가 있는 새 기록에서만 나온다. 매치 시각과 섞으면 "게임이
    // 있던 시간"과 "접속한 시간"이 한 칸에 더해져 둘 다 못 믿게 된다.
    const DOW_LABELS = ['일', '월', '화', '수', '목', '금', '토'];
    const hourMap = new Map(hourly.map((r) => [`${r.dow}:${r.hour}`, Number(r.users || 0)]));
    const hourMax = hourly.reduce((m, r) => Math.max(m, Number(r.users || 0)), 0);
    const hourTotals = Array.from({ length: 24 }, (_, h) =>
      hourly.filter((r) => Number(r.hour) === h).reduce((a, r) => a + Number(r.users || 0), 0));
    const peakHour = hourTotals.indexOf(Math.max(...hourTotals, 0));
    const heatCell = (n) => {
      if (hourMax <= 0) return 'background:#f6f4f0';
      const t = n / hourMax;
      if (n === 0) return 'background:#f6f4f0';
      // 한 색의 농도로만 표현한다. 색을 여러 개 쓰면 "짙은 빨강"과 "짙은
      // 파랑" 중 어느 쪽이 큰지 범례를 봐야 알 수 있다.
      return `background:rgba(47,111,208,${(0.12 + t * 0.78).toFixed(2)});color:${t > 0.55 ? '#fff' : '#1f2328'}`;
    };
    const heatmap = hourMax > 0
      ? `<div class="table-wrap"><table style="font-size:11.5px">
          <tr><th style="text-align:left">요일</th>
            ${Array.from({ length: 24 }, (_, h) => `<th style="text-align:center;padding:4px 2px">${h}</th>`).join('')}</tr>
          ${DOW_LABELS.map((label, dow) => `<tr>
            <td style="font-weight:700;white-space:nowrap">${label}</td>
            ${Array.from({ length: 24 }, (_, h) => {
              const n = hourMap.get(`${dow}:${h}`) || 0;
              return `<td style="text-align:center;padding:5px 2px;${heatCell(n)}"
                title="${label}요일 ${h}시 · ${formatNumber(n)}명">${n || ''}</td>`;
            }).join('')}
          </tr>`).join('')}
        </table></div>
        <div style="font-size:12px;color:var(--muted);margin-top:8px;line-height:1.6">
          칸의 숫자는 그 시간대에 접속한 유저 수(유저·날짜 기준)입니다. 한 사람이 같은
          시간대에 여러 번 들어와도 1 로 셉니다 — 궁금한 것은 몇 명이 있었나이지,
          누가 새로고침을 몇 번 했나가 아니기 때문입니다.<br>
          <b>푸시·점검·이벤트 시각을 고를 때 이 표를 봅니다.</b> 가장 붐비는 시간에 점검을 걸면
          그만큼 많은 사람이 끊깁니다.
        </div>`
      : `<div class="empty">접속 시간대 기록이 아직 없습니다.
          ${exactFrom ? '' : '접속 기록을 남기기 시작한 뒤부터 쌓입니다.'}</div>`;

    const stickyTable = stickyUsers.length > 0
      ? `<div class="table-wrap"><table>
          <tr><th>유저</th><th>접속일</th><th>접속 횟수</th><th>레벨</th><th>게임</th>
              <th>가입일</th><th>마지막 접속</th></tr>
          ${stickyUsers.map((u) => `<tr>
            <td><a href="/tc-backstage/users/${encodeURIComponent(u.nickname)}" style="font-weight:700">${escapeHtml(u.nickname)}</a>
              ${u.device_platform ? `<span style="font-size:11px;color:#aaa"> ${escapeHtml(u.device_platform)}</span>` : ''}</td>
            ${barCell(u.days, maxOf(stickyUsers, 'days'), '#2f6fd0')}
            <td>${Number(u.sessions) > 0 ? formatNumber(u.sessions) : '-'}</td>
            <td>${formatNumber(u.level || 0)}</td>
            <td>${formatNumber(u.total_games || 0)}</td>
            <td style="font-size:12px;color:#888;white-space:nowrap">${u.join_day ? escapeHtml(formatDateInput(new Date(u.join_day))) : '-'}</td>
            <td style="font-size:12px;color:#888;white-space:nowrap">${formatDate(u.last_seen_at)}</td>
          </tr>`).join('')}
        </table></div>`
      : '<div class="empty">활동 기록이 없습니다</div>';

    // 유입 경로. auth_provider 가 사실상 유일한 단서다 — 광고 파라미터
    // 같은 건 받지 않으므로 "어디서 왔나"는 모르고 "무엇으로 가입했나"
    // 까지만 말할 수 있다.
    const PROVIDER_LABELS = {
      local: '아이디·비밀번호', kakao: '카카오', google: '구글', apple: '애플',
    };
    const acqTotal = acqBreakdown.reduce((a, r) => a + Number(r.signups || 0), 0);
    const acqTable = acqBreakdown.length > 0
      ? `<div class="table-wrap"><table>
          <tr><th>가입 수단</th><th>플랫폼</th><th>가입</th><th>비중</th></tr>
          ${acqBreakdown.map((r) => `<tr>
            <td style="font-weight:700">${escapeHtml(PROVIDER_LABELS[r.provider] || r.provider)}</td>
            <td>${r.platform === 'ios' ? 'iOS' : r.platform === 'android' ? 'AOS' : '<span style="color:#bbb">미확인</span>'}</td>
            ${barCell(r.signups, maxOf(acqBreakdown, 'signups'), '#5f62d6')}
            <td>${pctText(r.signups, acqTotal)}</td>
          </tr>`).join('')}
        </table></div>`
      : '<div class="empty">이 기간에 가입한 유저가 없습니다</div>';

    const usersTabContent = `
      ${summaryStrip([
        { label: '고착도 (DAU÷MAU)',
          value: userSum.stickiness === null || userSum.stickiness === undefined
            ? '-' : formatPercent(userSum.stickiness * 100, 1),
          meta: userSum.stickiness
            ? `한 달에 온 사람이 평균 ${(userSum.stickiness * 30).toFixed(1)}일 접속`
            : '비교할 기록이 없습니다' },
        { label: 'D+1 재방문', value: pctText(cohortTotals.d1, cohortTotals.d1size, 0),
          meta: cohortTotals.d1size > 0
            ? `가입 ${formatNumber(cohortTotals.d1size)}명 중 ${formatNumber(cohortTotals.d1)}명이 다음 날 복귀`
            : '판정할 코호트가 없습니다' },
        { label: '1주 안 재방문', value: pctText(cohortTotals.w1, cohortTotals.w1size, 0),
          meta: '가입 후 7일 안에 한 번이라도 복귀' },
        { label: '한 번만 온 사람', value: pctText(visitFreq.d1, freqUsers, 0),
          valueColor: pctOf(visitFreq.d1, freqUsers) > 60 ? '#c0563f' : undefined,
          meta: `활동 ${formatNumber(freqUsers)}명 중 ${formatNumber(visitFreq.d1 || 0)}명` },
        { label: '붐비는 시간', value: hourMax > 0 ? `${peakHour}시` : '-',
          meta: hourMax > 0 ? `그 시간대 누적 ${formatNumber(hourTotals[peakHour])}명` : '기록 없음' },
      ])}
      <div class="card" style="border-left:4px solid #b3a429">
        <div style="font-size:12.5px;color:var(--muted);line-height:1.7">
          <b>이 탭의 숫자는 무엇을 세는가</b><br>
          활동 = 접속 기록이 있거나, 그날 게임·골드·미션 기록이 남은 사람.
          봇과 탈퇴 계정은 빠집니다.<br>
          ${approxNote}
        </div>
      </div>
      <div class="card-actions">
        ${(statActions.users || []).map((a) => `<a href="${a.href}" class="btn btn-secondary">${escapeHtml(a.label)}</a>`).join('')}
      </div>
      <details class="chart-foldout" open>
        <summary>활동 유저 · 신규 · 가입 추이</summary>
        <div class="card-body"><div style="position:relative;height:300px"><canvas id="activeChart"></canvas></div></div>
      </details>
      <div class="card">
        <h3>재방문 <span style="font-size:13px;color:#8a8f98;font-weight:600">· 가입일별 코호트</span></h3>
        <div style="font-size:12.5px;color:var(--muted);line-height:1.6;margin-bottom:12px">
          가입한 날을 기준으로 며칠 뒤에 다시 왔는지입니다. <b>D+1 이 첫 경험이 괜찮았는지를
          가장 빨리 말해줍니다.</b> 아직 그 날짜가 오지 않은 칸은 비워 둡니다 —
          0% 로 채우면 최근에 가입한 사람들이 전부 떠난 것처럼 보입니다.
        </div>
        ${cohortTable}
      </div>
      <div class="card">
        <h3>접속 빈도 <span style="font-size:13px;color:#8a8f98;font-weight:600">· 기간 내 며칠 왔는지</span></h3>
        ${freqTable}
        <div style="height:12px"></div>
        <div class="soft-panel">
          ${metricLine('활동 유저', `${formatNumber(freqUsers)}명`)}
          ${metricLine('평균 접속일', `${Number(visitFreq.avg_days || 0).toFixed(2)}일`)}
          ${metricLine('최다 접속일', `${formatNumber(visitFreq.max_days || 0)}일`)}
          ${metricLine('전체 가입자 중 활동', pctText(freqUsers, userSum.totalUsers))}
        </div>
      </div>
      <div class="card">
        <h3>접속 시간대 <span style="font-size:13px;color:#8a8f98;font-weight:600">· 요일 × 시(KST)</span></h3>
        ${heatmap}
      </div>
      <div class="card">
        <h3>자주 오는 유저 <span style="font-size:13px;color:#8a8f98;font-weight:600">· 접속일 많은 순 상위 ${stickyUsers.length}명</span></h3>
        <div style="font-size:12.5px;color:var(--muted);line-height:1.6;margin-bottom:12px">
          랭킹이 아니라 명단입니다. 이 사람들이 어디서 막히는지가 다음에 고칠 것을 알려주고,
          <b>갑자기 사라지면 그게 가장 빠른 경고</b>입니다.
        </div>
        ${stickyTable}
      </div>
      <details class="chart-foldout">
        <summary>가입 추이 상세</summary>
        <div class="card-body"><div style="position:relative;height:300px"><canvas id="signupChart"></canvas></div></div>
      </details>
      <div class="card">
        <h3>유입 경로 <span style="font-size:13px;color:#8a8f98;font-weight:600">· 가입 수단과 플랫폼</span></h3>
        <div style="font-size:12.5px;color:var(--muted);line-height:1.6;margin-bottom:12px">
          알 수 있는 것은 <b>무엇으로 가입했나</b>까지입니다. 광고·링크 출처는 받지 않으므로
          "어디서 왔나"는 이 화면으로 답할 수 없습니다.
        </div>
        ${acqTable}
      </div>
      <div class="card">
        <h3>일자별 활동</h3>
        ${activeTable}
      </div>
      <div class="card">
        <h3>일자별 가입</h3>
        ${signupTable}
      </div>
    `;

    // ── 미션·토큰 탭 ──────────────────────────────────────────────────
    //
    // 세 가지 질문에 답한다: 어떤 미션이 안 깨지는가(난이도), 토큰이
    // 쌓이고만 있는가(경제), 미션을 하는 사람이 몇 %인가(참여).
    const GAME_LABELS = {
      tichu: '티츄', mighty: '마이티', skull_king: '스컬킹', love_letter: '러브레터',
    };
    // 미션 관리·장부 화면과 같은 표를 쓴다. 다른 이름표를 쓰면 같은 미션이
    // 화면마다 다르게 보이고, 어느 쪽이 맞는지 확인하러 가게 된다.
    //
    // 전에 있던 missionLabels.missionTitle 은 존재하지 않는 함수였다.
    // try/catch 가 그 사실을 가려서, 이 표만 조용히 raw 키를 보여주고 있었다.
    // 모르는 키는 키를 그대로 보여준다 — 빈 칸보다 낫고, 정의에는 있는데
    // 라벨이 빠진 미션을 눈에 띄게 하는 역할도 한다.
    const missionName = (key) => missionLabels.MISSION_LABEL_KO[key] || key;

    // 발행된 미션만 난이도 판정에 쓴다. 한 번도 안 뽑힌 미션은 완료율이
    // 없으므로 섞으면 표가 빈 줄로 가득해진다 — 대신 아래에 따로 세운다.
    const msPicked = ms.missions.filter((m) => m.picked > 0);
    const msNeverPicked = ms.missions.filter((m) => m.picked === 0 && m.enabled);
    const msSorted = [...msPicked].sort((a, b) => {
      // 완료율이 낮은 것부터. 조정이 필요한 미션이 위로 온다.
      const ar = a.doneRate === null ? 2 : a.doneRate;
      const br = b.doneRate === null ? 2 : b.doneRate;
      if (ar !== br) return ar - br;
      return b.picked - a.picked;
    });
    const rateCell = (rate) => {
      if (rate === null) return '<td style="color:#ccc">진행 중</td>';
      const v = rate * 100;
      // 너무 낮으면 아무도 못 깨는 미션이고, 너무 높으면 조건이 없는
      // 미션이다. 양쪽 다 조정 대상이라 양쪽을 다 빨갛게 둔다.
      const color = v < 25 ? '#c0563f' : v > 95 ? '#b35b19' : '#2e8b57';
      return `<td><span style="font-weight:700;color:${color}">${formatPercent(v, 0)}</span></td>`;
    };
    const missionTable = msSorted.length > 0
      ? `<div class="table-wrap"><table>
          <tr><th>미션</th><th>게임</th><th>발행</th><th>받은 사람</th><th>완료</th>
              <th>완료율</th><th>만료</th>
              <th title="미션을 고른 시각부터 깬 시각까지. 고른 시각을 남기기 시작한 뒤의 건만 셉니다 — 괄호 안이 그 건수입니다.">평균 소요 ⓘ</th>
              <th>실패 진행도</th><th>토큰</th></tr>
          ${msSorted.map((m) => `<tr>
            <td>
              <div style="font-weight:700">${escapeHtml(missionName(m.key))}</div>
              <div class="muted mono" style="font-size:11px">${escapeHtml(m.key)}</div>
              ${!m.enabled ? '<span class="badge" style="background:#f5f5f5;color:#999">꺼짐</span>' : ''}
            </td>
            <td style="white-space:nowrap">${escapeHtml(GAME_LABELS[m.game] || m.game || '-')}</td>
            ${barCell(m.picked, maxOf(msSorted, 'picked'), '#7a6bd0')}
            <td>${formatNumber(m.pickers)}</td>
            <td style="color:#2e8b57;font-weight:700">${formatNumber(m.done)}</td>
            ${rateCell(m.doneRate)}
            <td style="color:#c0563f">${formatNumber(m.expired)}</td>
            <td style="white-space:nowrap">${m.avgMinutes === null ? '-'
              : `${m.avgMinutes >= 60 ? `${(m.avgMinutes / 60).toFixed(1)}시간` : `${m.avgMinutes}분`}`
                + `<span style="color:#999;font-size:11px"> (${formatNumber(m.avgMinutesN)}건)</span>`}</td>
            <td>${m.avgFailProgress === null ? '-' : formatPercent(m.avgFailProgress * 100, 0)}</td>
            <td style="color:#b35b19;font-weight:700">${formatNumber(m.tokensAwarded)}</td>
          </tr>`).join('')}
        </table></div>`
      : '<div class="empty">이 기간에 발행된 미션이 없습니다</div>';

    const msDailyTable = ms.daily.length > 0
      ? `<div class="table-wrap"><table>
          <tr><th>날짜</th><th>발행</th><th>받은 사람</th><th>완료</th><th>완료율</th><th>지급 토큰</th></tr>
          ${ms.daily.map((r) => `<tr>
            <td style="white-space:nowrap">${escapeHtml(formatDateInput(new Date(r.kst_day)))}</td>
            ${barCell(r.picked, maxOf(ms.daily, 'picked'), '#7a6bd0')}
            <td>${formatNumber(r.pickers)}</td>
            <td style="color:#2e8b57;font-weight:700">${formatNumber(r.done)}</td>
            <td>${pctText(r.done, r.picked)}</td>
            <td style="color:#b35b19;font-weight:700">${formatNumber(r.tokens)}</td>
          </tr>`).join('')}
        </table></div>`
      : '<div class="empty">미션 기록이 없습니다</div>';

    // 토큰 경제. 발행이 사용을 계속 앞지르면 상점에 살 것이 없다는 뜻이다.
    const msIssued = ms.tokenDaily.reduce((a, r) => a + Number(r.issued || 0), 0);
    const msSpent = ms.tokenDaily.reduce((a, r) => a + Number(r.spent || 0), 0);
    const prevMs = prevMissionStats || { tokenDaily: [], engagement: {} };
    const prevMsEng = prevMs.engagement || {};
    const prevMsIssued = (prevMs.tokenDaily || []).reduce((a, r) => a + Number(r.issued || 0), 0);
    const prevMsSpent = (prevMs.tokenDaily || []).reduce((a, r) => a + Number(r.spent || 0), 0);
    const tokenTable = ms.tokenDaily.length > 0
      ? `<div class="table-wrap"><table>
          <tr><th>날짜</th><th>발행</th><th>사용</th><th>순증</th></tr>
          ${ms.tokenDaily.map((r) => `<tr>
            <td style="white-space:nowrap">${escapeHtml(formatDateInput(new Date(r.kst_day)))}</td>
            ${barCell(r.issued, maxOf(ms.tokenDaily, 'issued'), '#2e8b57')}
            ${barCell(r.spent, maxOf(ms.tokenDaily, 'spent'), '#c0563f')}
            <td style="font-weight:700;color:${Number(r.net) >= 0 ? '#1f2328' : '#c0563f'}">${formatNumber(r.net)}</td>
          </tr>`).join('')}
        </table></div>`
      : '<div class="empty">토큰 거래가 없습니다</div>';

    const REASON_LABELS = {
      mission: '미션 보상', shop: '토큰 상점', bubble: '말풍선',
      room_highlight: '방 강조', admin: '운영자 지급',
    };
    const reasonTable = ms.tokenByReason.length > 0
      ? `<div class="table-wrap"><table>
          <tr><th>사유</th><th>건수</th><th>발행</th><th>사용</th></tr>
          ${ms.tokenByReason.map((r) => `<tr>
            <td style="font-weight:700">${escapeHtml(REASON_LABELS[r.reason] || r.reason)}</td>
            <td>${formatNumber(r.events)}</td>
            <td style="color:#2e8b57">${r.issued > 0 ? formatNumber(r.issued) : '-'}</td>
            <td style="color:#c0563f">${r.spent > 0 ? formatNumber(r.spent) : '-'}</td>
          </tr>`).join('')}
        </table></div>`
      : '<div class="empty">토큰 거래가 없습니다</div>';

    const streakRows = [
      { label: '1일', n: Number(msStreak.s1 || 0), color: '#c0563f' },
      { label: '2~3일', n: Number(msStreak.s2_3 || 0), color: '#d88c38' },
      { label: '4~6일', n: Number(msStreak.s4_6 || 0), color: '#b3a429' },
      { label: '7일 이상', n: Number(msStreak.s7 || 0), color: '#2e8b57' },
    ];
    const streakUsers = Number(msStreak.users || 0);
    const streakTable = streakUsers > 0
      ? `<div class="table-wrap"><table>
          <tr><th>연속 달성일</th><th>유저</th><th>비중</th></tr>
          ${streakRows.map((r) => `<tr>
            <td>${r.label}</td>
            ${barCell(r.n, maxOf(streakRows, 'n'), r.color)}
            <td>${pctText(r.n, streakUsers)}</td>
          </tr>`).join('')}
        </table></div>`
      : '<div class="empty">연속 달성 기록이 없습니다</div>';

    const rerollTable = ms.rerolls.length > 0
      ? `<div class="table-wrap"><table>
          <tr><th>게임</th><th>새로고침</th><th>쓴 사람</th></tr>
          ${ms.rerolls.map((r) => `<tr>
            <td style="font-weight:700">${escapeHtml(GAME_LABELS[r.game] || r.game)}</td>
            ${barCell(r.used, maxOf(ms.rerolls, 'used'), '#5f62d6')}
            <td>${formatNumber(r.users)}</td>
          </tr>`).join('')}
        </table></div>`
      : '<div class="empty">새로고침을 쓴 사람이 없습니다</div>';

    const missionsTabContent = `
      ${summaryStrip([
        { label: '미션 완료율', value: pctText(msEng.dones, msEng.picks, 0),
          meta: `발행 ${formatNumber(msEng.picks || 0)}개 중 ${formatNumber(msEng.dones || 0)}개 완료` },
        { label: '하나라도 깬 사람',
          value: msEng.completerRate == null ? '-' : formatPercent(msEng.completerRate * 100, 0),
          meta: `미션 받은 ${formatNumber(msEng.pickers || 0)}명 중 ${formatNumber(msEng.completers || 0)}명` },
        { label: '1인당 완료', value: msEng.perPicker == null ? '-' : msEng.perPicker.toFixed(2),
          meta: `하루 최대 ${missions.defs.DAILY_PICKS}개까지 받습니다` },
        { label: '토큰 발행 ÷ 사용',
          value: msSpent > 0 ? `${(msIssued / msSpent).toFixed(2)}배` : msIssued > 0 ? '사용 없음' : '-',
          valueColor: msSpent > 0 && msIssued / msSpent > 2 ? '#c0563f' : undefined,
          meta: `발행 ${formatNumber(msIssued)} · 사용 ${formatNumber(msSpent)}` },
        { label: '쌓여 있는 토큰', value: formatNumber(msHold.outstanding || 0),
          meta: `보유자 ${formatNumber(msHold.holders || 0)}명 · 평균 ${Number(msHold.avg_balance || 0).toFixed(1)}개` },
      ])}
      <div class="card-actions">
        ${(statActions.missions || []).map((a) => `<a href="${a.href}" class="btn btn-secondary">${escapeHtml(a.label)}</a>`).join('')}
      </div>
      <details class="chart-foldout" open>
        <summary>미션 발행·완료와 토큰 흐름</summary>
        <div class="card-body"><div style="position:relative;height:300px"><canvas id="missionChart"></canvas></div></div>
      </details>
      <div class="card">
        <h3>미션별 난이도 <span style="font-size:13px;color:#8a8f98;font-weight:600">· 완료율 낮은 순</span></h3>
        <div style="font-size:12.5px;color:var(--muted);line-height:1.7;margin-bottom:12px">
          완료율은 <b>끝난 미션만</b>으로 냅니다(완료 + 만료). 진행 중인 건은 실패가 아니고,
          넣으면 오늘 발행된 미션 때문에 모든 미션의 완료율이 내려갑니다.<br>
          <b>25% 아래는 아무도 못 깨는 미션</b>, <b>95% 위는 조건이 사실상 없는 미션</b>이라
          양쪽 다 빨갛게 둡니다. 실패 진행도가 높은데 완료율이 낮으면 "거의 다 갔는데
          시간이 모자란" 미션이라 목표치만 낮추면 됩니다.
        </div>
        ${missionTable}
        ${msNeverPicked.length > 0 ? `<div style="margin-top:14px;padding:11px 13px;border-radius:9px;
          background:var(--surface-strong);font-size:12.5px;line-height:1.7">
          <b>켜져 있는데 이 기간에 한 번도 발행되지 않은 미션 ${msNeverPicked.length}개</b> —
          후보 가중치나 조건을 확인해 보세요.<br>
          <span class="mono" style="color:#5A4038">${msNeverPicked.slice(0, 20).map((m) => escapeHtml(m.key)).join(', ')}${msNeverPicked.length > 20 ? ` … 외 ${msNeverPicked.length - 20}개` : ''}</span>
        </div>` : ''}
      </div>
      <div class="card">
        <h3>토큰 경제 <span style="font-size:13px;color:#8a8f98;font-weight:600">· 발행과 사용의 균형</span></h3>
        <div style="font-size:12.5px;color:var(--muted);line-height:1.7;margin-bottom:12px">
          발행이 사용을 계속 앞지르면 토큰이 쌓이기만 하고, 그건 <b>상점에 살 것이 없다는
          뜻</b>입니다. 반대로 사용이 발행을 넘으면 모으는 데 너무 오래 걸립니다.
        </div>
        <div class="soft-panel">
          ${metricLine('기간 발행', formatNumber(msIssued))}
          ${metricLine('기간 사용', formatNumber(msSpent))}
          ${metricLine('기간 순증', formatNumber(msIssued - msSpent))}
          ${metricLine('누적 발행(전체 기간)', formatNumber(msHold.lifetime_earned || 0))}
          ${metricLine('지금 쌓여 있는 양', formatNumber(msHold.outstanding || 0))}
          ${metricLine('최다 보유자', `${formatNumber(msHold.top_balance || 0)}개`)}
        </div>
        <div style="height:14px"></div>
        ${tokenTable}
        <div style="height:14px"></div>
        <h3 style="font-size:14px">사유별</h3>
        ${reasonTable}
      </div>
      <div class="card">
        <h3>참여와 잠김</h3>
        <div style="font-size:12.5px;color:var(--muted);line-height:1.7;margin-bottom:12px">
          연속 달성일이 ${missions.defs.STREAK_BONUS_DAYS}일에 닿으면 보너스
          ${missions.defs.STREAK_BONUS_TOKENS}토큰이 나갑니다. <b>7일 이상 칸이 비어 있으면
          그 보너스는 설계상 존재하지만 아무도 받지 못하는 것</b>입니다.<br>
          새로고침이 많이 쓰이면 처음 보여 준 후보가 잘 맞지 않는다는 신호입니다.
        </div>
        ${streakTable}
        <div style="height:14px"></div>
        <h3 style="font-size:14px">미션 새로고침</h3>
        ${rerollTable}
      </div>
      <div class="card">
        <h3>일자별 미션</h3>
        ${msDailyTable}
      </div>
    `;

    const economyTabContent = `
      ${summaryStrip([
        { label: '평균 순변동', value: avgNetPerBucket.toFixed(1), meta: bucket === 'hour' ? '시간대당 평균' : '일자당 평균' },
        { label: '흑자 구간', value: formatNumber(positiveNetBuckets), meta: `${Math.max(goldSeries.length, 1)}개 구간 중` },
        { label: '최대 획득 시점', value: peakEarnRow ? formatBucket(peakEarnRow.bucket_time, bucket) : '-', meta: peakEarnRow ? `${formatNumber(peakEarnRow.earned)} 골드` : '데이터 없음' },
      ])}
      <div class="card-actions">
        ${(statActions.economy || []).map((action) => `<a href="${action.href}" class="btn btn-secondary">${escapeHtml(action.label)}</a>`).join('')}
      </div>
      <details class="chart-foldout" open>
        <summary>골드 획득 / 소모 추이</summary>
        <div class="card-body"><div style="position:relative;height:300px"><canvas id="goldChart"></canvas></div></div>
      </details>
      <div class="card">
        <h3>골드 흐름 상세</h3>
        <div class="soft-panel">
          ${metricLine('최대 소모 구간', peakSpendRow ? `${escapeHtml(formatBucket(peakSpendRow.bucket_time, bucket))} · ${formatNumber(peakSpendRow.spent)}` : '-')}
          ${metricLine('구간당 평균 획득', (Number(summary.goldEarned || 0) / Math.max(goldSeries.length, 1)).toFixed(1))}
          ${metricLine('구간당 평균 소모', (Number(summary.goldSpent || 0) / Math.max(goldSeries.length, 1)).toFixed(1))}
        </div>
        <div style="height:14px"></div>
        ${goldTable}
      </div>
    `;

    const peakAttendanceRow = [...attSeries].sort((a, b) =>
      Number(b.unique_claims || 0) - Number(a.unique_claims || 0))[0];
    const attendanceTable = attSeries.length > 0
      ? `<div class="table-wrap"><table>
          <tr><th>${bucket === 'hour' ? '시간대' : '날짜'}</th><th>출석 인원</th><th>7일차 완주</th><th>지급 골드</th></tr>
          ${attSeries.map(row => `<tr>
            <td style="white-space:nowrap">${formatBucket(row.bucket_time, bucket)}</td>
            ${barCell(row.unique_claims || 0, maxOf(attSeries, 'unique_claims'), '#2e8b57')}
            <td>${formatNumber(row.finales || 0)}</td>
            <td style="color:#b35b19;font-weight:700">${formatNumber(row.gold || 0)}</td>
          </tr>`).join('')}
        </table></div>`
      : '<div class="empty">기간 내 출석 데이터가 없습니다</div>';

    const attWeekLabel = (bt) => { try { return _kstDateFmt.format(new Date(bt)); } catch (_) { return String(bt); } };
    const attMonthLabel = (bt) => { try { return _kstDateFmt.format(new Date(bt)).slice(0, 7); } catch (_) { return String(bt); } };
    const attRollupTable = (rows, labelFn, firstCol) => rows.length > 0
      ? `<div class="table-wrap"><table>
          <tr><th>${firstCol}</th><th>출석 인원</th><th>총 출석</th><th>7일차 완주</th><th>지급 골드</th></tr>
          ${rows.map(row => `<tr>
            <td style="font-weight:700">${escapeHtml(labelFn(row.bucket_time))}</td>
            <td style="font-weight:700;color:#2e8b57">${formatNumber(row.unique_claims || 0)}</td>
            <td>${formatNumber(row.total_claims || 0)}</td>
            <td>${formatNumber(row.finales || 0)}</td>
            <td style="color:#b35b19;font-weight:700">${formatNumber(row.gold || 0)}</td>
          </tr>`).join('')}
        </table></div>`
      : '<div class="empty">기간 내 출석 데이터가 없습니다</div>';
    const attWeeklyTable = attRollupTable(attWeekly, attWeekLabel, '주 시작(월요일)');
    const attMonthlyTable = attRollupTable(attMonthly, attMonthLabel, '월');
    const attUsersTable = attTopUsers.length > 0
      ? `<div class="table-wrap"><table>
          <tr><th>닉네임</th><th>기간 출석</th><th>7일완주</th><th>현재 연속</th><th>누적 출석</th><th>지급 골드</th><th>최근 출석</th></tr>
          ${attTopUsers.map(u => `<tr>
            <td><a href="/tc-backstage/users/${encodeURIComponent(u.nickname || '')}" style="font-weight:700;color:var(--orange-deep);text-decoration:none">${escapeHtml(u.nickname || '-')}</a></td>
            <td style="font-weight:700">${formatNumber(u.claims || 0)}회</td>
            <td>${formatNumber(u.finales || 0)}</td>
            <td style="font-weight:700;color:#2e8b57">${formatNumber(u.current_streak || 0)}일</td>
            <td>${formatNumber(u.total_claims || 0)}</td>
            <td style="color:#b35b19;font-weight:700">${formatNumber(u.gold || 0)}</td>
            <td style="color:#8a8f98;font-size:12px">${escapeHtml(formatDate(u.last_claim))}</td>
          </tr>`).join('')}
        </table></div>`
      : '<div class="empty">기간 내 출석한 유저가 없습니다</div>';

    const attendanceTabContent = `
      ${summaryStrip([
        { label: '총 출석 횟수', value: formatNumber(attSum.total_claims || 0), meta: `고유 ${formatNumber(attSum.unique_claims || 0)}명` },
        { label: '완주율', value: attSum.unique_claims > 0 ? formatPercent((Number(attSum.finales || 0) * 100) / Number(attSum.unique_claims), 1) : '-', meta: '7일차 / 출석 인원' },
        { label: '구간 평균 인원', value: (Number(attSum.unique_claims || 0) / Math.max(attSeries.length, 1)).toFixed(1), meta: bucket === 'hour' ? '시간대당' : '일자당' },
        { label: '최대 출석 시점', value: peakAttendanceRow ? formatDate(peakAttendanceRow.bucket_time) : '-', meta: peakAttendanceRow ? `${formatNumber(peakAttendanceRow.unique_claims)} 명` : '데이터 없음' },
      ])}
      <div class="card-actions">
        ${(statActions.attendance || []).map((action) => `<a href="${action.href}" class="btn btn-secondary">${escapeHtml(action.label)}</a>`).join('')}
      </div>
      <div class="subtab-copy">1~6일차 50G · 7일차 1,000G · 광고 시청 후 KST 자정 기준 1일 1회. 출석 인원은 고유 유저 수입니다.</div>
      <details class="chart-foldout" open>
        <summary>출석 추이</summary>
        <div class="card-body"><div style="position:relative;height:300px"><canvas id="attChart"></canvas></div></div>
      </details>
      <div class="grid-2col">
        <div class="card">
          <h3>주간 출석</h3>
          <div style="height:8px"></div>
          ${attWeeklyTable}
        </div>
        <div class="card">
          <h3>월간 출석</h3>
          <div style="height:8px"></div>
          ${attMonthlyTable}
        </div>
      </div>
      <div class="grid-2col">
        <div class="card">
          <h3>일자별 출석</h3>
          <div style="height:8px"></div>
          ${attendanceTable}
        </div>
        <div class="card">
          <h3>출석 상세</h3>
          <div class="soft-panel">
            ${metricLine('총 출석 횟수', formatNumber(attSum.total_claims || 0))}
            ${metricLine('1인당 평균 출석', (Number(attSum.unique_claims || 0) > 0
              ? (Number(attSum.total_claims || 0) / Number(attSum.unique_claims)).toFixed(2) : '-'))}
            ${metricLine('최대 출석 시점', peakAttendanceRow ? `${escapeHtml(formatDate(peakAttendanceRow.bucket_time))} · ${formatNumber(peakAttendanceRow.unique_claims)}명` : '-')}
            ${metricLine('완주율(7일차/출석인원)', (attSum.unique_claims > 0 ? formatPercent((Number(attSum.finales || 0) * 100) / Number(attSum.unique_claims), 1) : '-'))}
          </div>
          <div style="font-size:12px;color:var(--muted);margin-top:10px;line-height:1.6">
            출석은 광고를 보고 누르는 버튼입니다. 그래서 이 숫자는 접속자 수가 아니라
            <b>보상을 받아 간 사람</b>이고, 접속·재방문은 유저 탭에서 봅니다.
          </div>
        </div>
      </div>
      <div class="card">
        <h3>출석 유저 <span style="font-size:13px;color:#8a8f98;font-weight:600">· 기간 내 출석 많은 순 상위 ${attTopUsers.length}명</span></h3>
        <div style="height:8px"></div>
        ${attUsersTable}
      </div>
    `;

    const shopTabContent = `
      ${summaryStrip([
        { label: '판매 아이템', value: formatNumber(summary.shopUniqueItems || 0), meta: '기간 내 팔린 종류' },
        { label: '객단가', value: avgPurchaseValue.toFixed(1), meta: '구매 1건당 골드' },
        { label: '구매자당 주문', value: purchasePerBuyer.toFixed(1), meta: '평균 구매 횟수' },
        { label: '최대 판매 구간', value: peakShopRow ? formatBucket(peakShopRow.bucket_time, bucket) : '-', meta: peakShopRow ? `${formatNumber(peakShopRow.purchase_count)}건` : '데이터 없음' },
        { label: '대표 상품', value: topShopItems[0] ? escapeHtml(topShopItems[0].item_name) : '-', meta: topShopItems[0] ? `${formatNumber(topShopItems[0].purchase_count)}건` : '데이터 없음' },
      ])}
      <div class="card-actions">
        ${(statActions.shop || []).map((action) => `<a href="${action.href}" class="btn btn-secondary">${escapeHtml(action.label)}</a>`).join('')}
      </div>
      <details class="chart-foldout" open>
        <summary>상점 판매 추이</summary>
        <div class="card-body"><div style="position:relative;height:300px"><canvas id="shopSalesChart"></canvas></div></div>
      </details>
      <div class="card">
        <h3>베스트셀러 아이템</h3>
        ${topShopItemsTable}
      </div>
      <div class="card">
        <h3>상점 판매 상세</h3>
        ${shopSalesTable}
      </div>
    `;

    const platRow = (name, p, feeRate) => `<tr>
      <td style="font-weight:700">${name}</td>
      <td>${formatNumber(p.count || 0)}</td>
      <td style="color:#2e7d32;font-weight:600">${won(p.gross || 0)}</td>
      <td style="color:#c62828">${formatNumber(p.refundCount || 0)}건 · ${won(p.refundAmount || 0)}</td>
      <td style="font-weight:600">${won(p.net || 0)}</td>
      <td>${pct(feeRate)} · -${won(p.fee || 0)}</td>
      <td style="font-weight:800;color:#1565c0">${won(p.settlement || 0)}</td>
    </tr>`;
    const iapPlatformTable = `<div class="table-wrap"><table>
      <tr><th>플랫폼</th><th>결제</th><th>추정매출</th><th>환불</th><th>순매출</th><th>수수료</th><th>정산추정</th></tr>
      ${platRow('iOS (App Store)', iapIos, iap.feeRates.ios)}
      ${platRow('Android (Play)', iapAos, iap.feeRates.android)}
      <tr style="background:#fafafa">
        <td style="font-weight:800">합계</td>
        <td style="font-weight:700">${formatNumber(iapTot.count || 0)}</td>
        <td style="font-weight:700;color:#2e7d32">${won(iapTot.gross || 0)}</td>
        <td style="color:#c62828">${formatNumber(iapTot.refundCount || 0)}건 · ${won(iapTot.refundAmount || 0)}</td>
        <td style="font-weight:700">${won(iapTot.net || 0)}</td>
        <td>-${won(iapTot.fee || 0)}</td>
        <td style="font-weight:800;color:#1565c0">${won(iapTot.settlement || 0)}</td>
      </tr>
    </table></div>`;
    const iapSeriesTable = iapSeries.length > 0
      ? `<div class="table-wrap"><table>
          <tr><th>${bucket === 'hour' ? '시간대' : '날짜'}</th><th>결제</th><th>추정매출</th><th>환불</th><th>순매출</th></tr>
          ${iapSeries.map(row => `<tr>
            <td style="white-space:nowrap">${formatBucket(row.bucket_time, bucket)}</td>
            <td style="font-weight:700">${formatNumber(row.paidCount || 0)}</td>
            ${barCell(row.gross || 0, maxOf(iapSeries, 'gross'), '#2e8b57', won(row.gross || 0))}
            <td style="color:#c62828">${formatNumber(row.refundCount || 0)}건 · ${won(row.refundAmount || 0)}</td>
            <td style="font-weight:700">${won(row.net || 0)}</td>
          </tr>`).join('')}
        </table></div>`
      : '<div class="empty">기간 내 결제 데이터가 없습니다 (production 기준)</div>';

    const paymentTabContent = `
      ${summaryStrip([
        { label: '결제 건수', value: formatNumber(iapTot.count || 0), meta: `환불 ${formatNumber(iapTot.refundCount || 0)}건` },
        { label: '건당 평균', value: won((iapTot.count || 0) > 0 ? (iapTot.gross || 0) / iapTot.count : 0), meta: '추정 매출 기준' },
        { label: 'iOS 정산추정', value: won(iapIos.settlement || 0), meta: `${formatNumber(iapIos.count || 0)}건 · 수수료 ${pct(iap.feeRates.ios)}` },
        { label: 'Android 정산추정', value: won(iapAos.settlement || 0), meta: `${formatNumber(iapAos.count || 0)}건 · 수수료 ${pct(iap.feeRates.android)}` },
        { label: '수수료 합계', value: won(iapTot.fee || 0), valueColor: '#c0563f', meta: '순매출에서 차감' },
      ])}
      <div class="card-actions">
        ${(statActions.payment || []).map((action) => `<a href="${action.href}" class="btn btn-secondary">${escapeHtml(action.label)}</a>`).join('')}
      </div>
      <div class="subtab-copy">production 결제만 집계. 매출은 <b>원화 정가 기준 추정치</b>(환율·해외통화·세금 제외), 정산추정은 수수료 App Store ${pct(iap.feeRates.ios)} / Google Play ${pct(iap.feeRates.android)} 차감. 실제 정산액은 스토어 콘솔 기준입니다.</div>
      <details class="chart-foldout" open>
        <summary>매출 추이 (추정)</summary>
        <div class="card-body"><div style="position:relative;height:300px"><canvas id="iapChart"></canvas></div></div>
      </details>
      <div class="grid-2col">
        <div class="card">
          <h3>플랫폼별 매출·정산추정</h3>
          <div style="height:8px"></div>
          ${iapPlatformTable}
        </div>
        <div class="card">
          <h3>기간별 추이</h3>
          <div class="soft-panel">
            ${metricLine('추정 매출 합계', won(iapTot.gross || 0))}
            ${metricLine('환불 합계', `${formatNumber(iapTot.refundCount || 0)}건 · ${won(iapTot.refundAmount || 0)}`)}
            ${metricLine('순매출(환불차감)', won(iapTot.net || 0))}
            ${metricLine('정산추정 합계', won(iapTot.settlement || 0))}
          </div>
          <div style="height:14px"></div>
          ${iapSeriesTable}
        </div>
      </div>
    `;

    const tabContentMap = {
      users: usersTabContent,
      games: gamesTabContent,
      missions: missionsTabContent,
      economy: economyTabContent,
      shop: shopTabContent,
      payment: paymentTabContent,
      attendance: attendanceTabContent,
    };

    // The few numbers that matter per tab, pinned at the top with a vs-previous
    // -period delta. cur/prev feed deltaPill; fmt defaults to formatNumber.
    const heroKpis = {
      games: [
        { label: '전체 게임', cur: summary.totalGames, prev: prevSummary.totalGames },
        { label: '티츄', cur: summary.tichuGames, prev: prevSummary.tichuGames },
        { label: '스컬킹', cur: summary.skullGames, prev: prevSummary.skullGames },
        { label: '마이티', cur: summary.mightyGames, prev: prevSummary.mightyGames },
        { label: '랭크전', cur: summary.rankedGames, prev: prevSummary.rankedGames },
      ],
      users: [
        // 활동이 맨 앞이다. 가입은 유입의 입구일 뿐이고, 그 사람들이 다시
        // 오는지가 이 탭이 답해야 하는 질문이다.
        { label: '활동 유저', cur: userSum.activeInRange, prev: prevUserSum.activeInRange, keep: true },
        { label: 'DAU', cur: userSum.dau, prev: prevUserSum.dau, keep: true },
        { label: 'WAU', cur: userSum.wau, prev: prevUserSum.wau },
        { label: 'MAU', cur: userSum.mau, prev: prevUserSum.mau },
        { label: '신규 가입', cur: summary.totalSignups, prev: prevSummary.totalSignups, keep: true },
        { label: 'iOS 가입', cur: summary.iosSignups, prev: prevSummary.iosSignups },
        { label: 'AOS 가입', cur: summary.androidSignups, prev: prevSummary.androidSignups },
      ],
      missions: [
        { label: '미션 발행', cur: msEng.picks, prev: prevMsEng.picks, keep: true },
        { label: '미션 완료', cur: msEng.dones, prev: prevMsEng.dones, keep: true, color: '#2e8b57' },
        { label: '미션 받은 사람', cur: msEng.pickers, prev: prevMsEng.pickers, keep: true },
        { label: '토큰 발행', cur: msIssued, prev: prevMsIssued, keep: true, color: '#2e8b57' },
        { label: '토큰 사용', cur: msSpent, prev: prevMsSpent, keep: true, color: '#c0563f' },
      ],
      economy: [
        { label: '획득 골드', cur: summary.goldEarned, prev: prevSummary.goldEarned, color: '#2e8b57' },
        { label: '소모 골드', cur: summary.goldSpent, prev: prevSummary.goldSpent, color: '#c0563f' },
        { label: '순변동', cur: summary.goldNet, prev: prevSummary.goldNet, color: (summary.goldNet || 0) >= 0 ? '#1f2328' : '#c0563f' },
      ],
      shop: [
        { label: '상점 구매', cur: summary.shopPurchases, prev: prevSummary.shopPurchases },
        { label: '상점 지출', cur: summary.shopGoldSpent, prev: prevSummary.shopGoldSpent },
        { label: '구매자', cur: summary.shopBuyers, prev: prevSummary.shopBuyers },
      ],
      payment: [
        { label: '추정 매출', cur: iapTot.gross, prev: prevIapTot.gross, fmt: won },
        { label: '환불', cur: iapTot.refundAmount, prev: prevIapTot.refundAmount, fmt: won, color: '#c0563f' },
        { label: '순매출', cur: iapTot.net, prev: prevIapTot.net, fmt: won },
        { label: '정산추정', cur: iapTot.settlement, prev: prevIapTot.settlement, fmt: won, color: '#1565c0' },
      ],
      attendance: [
        { label: '출석 인원', cur: attSum.unique_claims, prev: prevAttSum.unique_claims, color: '#2e8b57' },
        { label: '7일차 완주', cur: attSum.finales, prev: prevAttSum.finales, color: '#e65100' },
        { label: '지급 골드', cur: attSum.gold, prev: prevAttSum.gold, color: '#b35b19' },
      ],
    };

    const content = `
      <script src="https://cdn.jsdelivr.net/npm/chart.js@4/dist/chart.umd.min.js"></script>
      ${pageHeader('통계',
        '유저가 들어와서 다시 오는지(유저), 무엇을 하는지(게임·미션), 돈이 어떻게 도는지(골드·상점·결제)를 탭으로 나눠 봅니다.'
        + '<br>기간과 플랫폼은 아래에서 함께 바꿉니다 — 바꾼 조건은 탭을 옮겨도 유지됩니다.')}
      <div class="filter-card">
        <div class="filter-title">조회 조건</div>
        <form method="GET" action="/tc-backstage/stats" class="search-bar" style="align-items:end;flex-wrap:wrap">
          <input type="hidden" name="tab" value="${escapeHtml(statTab)}">
          <div style="min-width:160px">
            <div style="font-size:12px;color:#888;margin-bottom:6px">시작일</div>
            <input type="date" name="from" value="${escapeHtml(fromValue)}">
          </div>
          <div style="min-width:160px">
            <div style="font-size:12px;color:#888;margin-bottom:6px">종료일</div>
            <input type="date" name="to" value="${escapeHtml(toValue)}">
          </div>
          <div style="min-width:140px">
            <div style="font-size:12px;color:#888;margin-bottom:6px">집계 단위</div>
            <select name="bucket" style="padding:10px;border:1px solid #ddd;border-radius:8px;font-size:14px">
              <option value="day"${bucket === 'day' ? ' selected' : ''}>일별</option>
              <option value="hour"${bucket === 'hour' ? ' selected' : ''}>시간대별</option>
            </select>
          </div>
          <div style="min-width:140px">
            <div style="font-size:12px;color:#888;margin-bottom:6px">플랫폼</div>
            <select name="platform" style="padding:10px;border:1px solid #ddd;border-radius:8px;font-size:14px">
              <option value="">전체</option>
              <option value="ios"${platform === 'ios' ? ' selected' : ''}>iOS</option>
              <option value="android"${platform === 'android' ? ' selected' : ''}>AOS</option>
            </select>
          </div>
          <button type="submit" class="btn btn-primary">조회</button>
          <a href="/tc-backstage/stats" class="btn btn-secondary">초기화</a>
        </form>
      </div>
      <div class="preset-bar">
        ${presetLinks.map((item) => `<a href="${buildStatsLink({ preset: item.key })}" class="preset-link ${preset === item.key ? 'active' : ''}">${item.label}</a>`).join('')}
      </div>
      <div class="subtab-bar">
        ${statTabs.map((tab) => `
          <a href="${buildStatsTabLink(tab.key)}" class="subtab-link ${statTab === tab.key ? 'active' : ''}">
            <span>${escapeHtml(tab.label)}</span>
            <span style="font-size:11px;opacity:0.8">${escapeHtml(tab.desc)}</span>
          </a>
        `).join('')}
      </div>
      ${heroRail(heroKpis[statTab])}
      ${warningCards.length > 0 ? `
        <div class="status-strip">
          ${warningCards.map((card) => `
            <div class="status-card ${card.tone}">
              <div class="title">${escapeHtml(card.title)}</div>
              <div class="desc">${escapeHtml(card.desc)}</div>
            </div>
          `).join('')}
        </div>
      ` : ''}
      ${tabContentMap[statTab]}

      <script>
      (function() {
        const tooltipStyle = {
          backgroundColor: 'rgba(26,26,46,0.9)',
          titleFont: { size: 13 },
          bodyFont: { size: 12 },
          padding: 10,
          cornerRadius: 8,
        };
        const drilldownBase = ${JSON.stringify(buildStatsLink({ preset: null }))};
        function attachDrilldown(chart, bucketValues, targetTab) {
          if (!chart || !Array.isArray(bucketValues) || bucketValues.length === 0) return;
          chart.options.onClick = (_, elements) => {
            if (!elements || elements.length === 0) return;
            const index = elements[0].index;
            const raw = bucketValues[index];
            if (!raw) return;
            const d = new Date(raw);
            const year = d.getFullYear();
            const month = String(d.getMonth() + 1).padStart(2, '0');
            const day = String(d.getDate()).padStart(2, '0');
            const dateValue = year + '-' + month + '-' + day;
            const nextUrl = new URL(drilldownBase, window.location.origin);
            nextUrl.searchParams.set('tab', targetTab);
            nextUrl.searchParams.set('from', dateValue);
            nextUrl.searchParams.set('to', dateValue);
            nextUrl.searchParams.set('bucket', 'hour');
            window.location.href = nextUrl.pathname + nextUrl.search;
          };
          chart.update();
        }

        // Game chart - stacked bar
        const gameChartEl = document.getElementById('gameChart');
        if (gameChartEl) {
          const gameChart = new Chart(gameChartEl, {
          type: 'bar',
          data: {
            labels: ${JSON.stringify(gameChartLabels)},
            // 이 기간에 한 판도 없던 모드는 계열에서 뺀다. 0으로 깔린 막대와
            // 바닥을 기는 선이 범례 자리를 차지하면 실제로 돌아가는 모드를
            // 읽기가 더 어려워진다.
            datasets: [
              {
                label: '티츄',
                data: ${JSON.stringify(gameChartTichu)},
                backgroundColor: 'rgba(108,99,255,0.8)',
                borderRadius: 4,
                borderSkipped: false,
              },
              {
                label: '스컬킹',
                data: ${JSON.stringify(gameChartSK)},
                backgroundColor: 'rgba(255,112,67,0.8)',
                borderRadius: 4,
                borderSkipped: false,
              },
              {
                label: '러브레터',
                data: ${JSON.stringify(gameChartLL)},
                backgroundColor: 'rgba(233,30,99,0.8)',
                borderRadius: 4,
                borderSkipped: false,
              },
              {
                label: '마이티',
                data: ${JSON.stringify(gameChartMighty)},
                backgroundColor: 'rgba(123,31,162,0.8)',
                borderRadius: 4,
                borderSkipped: false,
              },
              {
                label: '랭크전',
                data: ${JSON.stringify(gameChartRanked)},
                type: 'line',
                borderColor: '#e65100',
                backgroundColor: 'rgba(230,81,0,0.1)',
                borderWidth: 2,
                pointRadius: 4,
                pointBackgroundColor: '#e65100',
                tension: 0.3,
                yAxisID: 'y',
              }
            ].filter((d) => d.data.some((v) => Number(v) > 0))
          },
          options: {
            responsive: true,
            maintainAspectRatio: false,
            interaction: { mode: 'index', intersect: false },
            plugins: {
              tooltip: tooltipStyle,
              legend: { position: 'top', labels: { usePointStyle: true, padding: 16 } },
            },
            scales: {
              x: { stacked: true, grid: { display: false } },
              y: {
                stacked: true,
                beginAtZero: true,
                ticks: { precision: 0 },
                grid: { color: 'rgba(0,0,0,0.05)' },
              },
            },
          }
        });
          attachDrilldown(gameChart, ${JSON.stringify(gameBucketTimes)}, 'games');
        }

        // Gold chart - bar + line
        const goldChartEl = document.getElementById('goldChart');
        if (goldChartEl) {
          const goldChart = new Chart(goldChartEl, {
          type: 'bar',
          data: {
            labels: ${JSON.stringify(goldChartLabels)},
            datasets: [
              {
                label: '획득',
                data: ${JSON.stringify(goldChartEarned)},
                backgroundColor: 'rgba(76,175,80,0.7)',
                borderRadius: 4,
                borderSkipped: false,
              },
              {
                label: '소모',
                data: ${JSON.stringify(goldChartSpent)},
                backgroundColor: 'rgba(229,57,53,0.7)',
                borderRadius: 4,
                borderSkipped: false,
              },
              {
                label: '순변동',
                data: ${JSON.stringify(goldChartNet)},
                type: 'line',
                borderColor: '#1565c0',
                backgroundColor: 'rgba(21,101,192,0.1)',
                borderWidth: 2,
                pointRadius: 4,
                pointBackgroundColor: '#1565c0',
                tension: 0.3,
                fill: true,
              }
            ]
          },
          options: {
            responsive: true,
            maintainAspectRatio: false,
            interaction: { mode: 'index', intersect: false },
            plugins: {
              tooltip: tooltipStyle,
              legend: { position: 'top', labels: { usePointStyle: true, padding: 16 } },
            },
            scales: {
              x: { grid: { display: false } },
              y: {
                beginAtZero: true,
                ticks: { precision: 0 },
                grid: { color: 'rgba(0,0,0,0.05)' },
              },
            },
          }
        });
          attachDrilldown(goldChart, ${JSON.stringify(goldBucketTimes)}, 'economy');
        }

        // 활동 유저 — 신규/재방문 누적 막대에 전체 선을 겹친다.
        //
        // 신규와 재방문을 쌓아서 보여주는 이유: 전체만 보면 "늘었다"까지만
        // 알 수 있고, 새로 들어와서 늘었는지 원래 있던 사람이 더 와서
        // 늘었는지는 할 일이 완전히 다르다.
        const activeChartEl = document.getElementById('activeChart');
        if (activeChartEl) {
          const activeChart = new Chart(activeChartEl, {
          type: 'bar',
          data: {
            labels: ${JSON.stringify(activeChartLabels)},
            datasets: [
              {
                label: '신규',
                data: ${JSON.stringify(activeChartNew)},
                backgroundColor: 'rgba(102,187,106,0.8)',
                borderRadius: 4,
                borderSkipped: false,
              },
              {
                label: '재방문',
                data: ${JSON.stringify(activeChartReturning)},
                backgroundColor: 'rgba(47,111,208,0.75)',
                borderRadius: 4,
                borderSkipped: false,
              },
              {
                label: '활동 유저',
                data: ${JSON.stringify(activeChartDau)},
                type: 'line',
                borderColor: '#6d4c41',
                backgroundColor: 'rgba(109,76,65,0.1)',
                borderWidth: 2,
                pointRadius: 3,
                pointBackgroundColor: '#6d4c41',
                tension: 0.3,
              }
            ]
          },
          options: {
            responsive: true,
            maintainAspectRatio: false,
            interaction: { mode: 'index', intersect: false },
            plugins: {
              tooltip: tooltipStyle,
              legend: { position: 'top', labels: { usePointStyle: true, padding: 16 } },
            },
            scales: {
              x: { stacked: true, grid: { display: false } },
              y: { stacked: true, beginAtZero: true, ticks: { precision: 0 },
                   grid: { color: 'rgba(0,0,0,0.05)' } },
            },
          }
        });
        }

        // 미션 — 발행·완료 막대에 토큰 발행/사용 선을 오른쪽 축으로.
        //
        // 축을 둘로 나눈 이유는 자리수가 다르다는 것뿐이다. 토큰은 미션
        // 하나당 한두 개라 같은 축에 두면 미션 막대에 눌려 바닥에 붙는다.
        const missionChartEl = document.getElementById('missionChart');
        if (missionChartEl) {
          const missionChart = new Chart(missionChartEl, {
          type: 'bar',
          data: {
            labels: ${JSON.stringify(missionChartLabels)},
            datasets: [
              {
                label: '발행',
                data: ${JSON.stringify(missionChartPicked)},
                backgroundColor: 'rgba(122,107,208,0.75)',
                borderRadius: 4,
                borderSkipped: false,
                yAxisID: 'y',
              },
              {
                label: '완료',
                data: ${JSON.stringify(missionChartDone)},
                backgroundColor: 'rgba(46,139,87,0.8)',
                borderRadius: 4,
                borderSkipped: false,
                yAxisID: 'y',
              },
              {
                label: '토큰 발행',
                data: ${JSON.stringify(missionChartTokensIssued)},
                type: 'line',
                borderColor: '#b35b19',
                borderWidth: 2,
                pointRadius: 3,
                pointBackgroundColor: '#b35b19',
                tension: 0.3,
                yAxisID: 'y1',
              },
              {
                label: '토큰 사용',
                data: ${JSON.stringify(missionChartTokensSpent)},
                type: 'line',
                borderColor: '#c0563f',
                borderWidth: 2,
                borderDash: [5, 4],
                pointRadius: 3,
                pointBackgroundColor: '#c0563f',
                tension: 0.3,
                yAxisID: 'y1',
              }
            ]
          },
          options: {
            responsive: true,
            maintainAspectRatio: false,
            interaction: { mode: 'index', intersect: false },
            plugins: {
              tooltip: tooltipStyle,
              legend: { position: 'top', labels: { usePointStyle: true, padding: 16 } },
            },
            scales: {
              x: { grid: { display: false } },
              y: { beginAtZero: true, ticks: { precision: 0 },
                   grid: { color: 'rgba(0,0,0,0.05)' },
                   title: { display: true, text: '미션' } },
              y1: { beginAtZero: true, position: 'right', ticks: { precision: 0 },
                    grid: { display: false },
                    title: { display: true, text: '토큰' } },
            },
          }
        });
        }

        const signupChartEl = document.getElementById('signupChart');
        if (signupChartEl) {
          const signupChart = new Chart(signupChartEl, {
          type: 'bar',
          data: {
            labels: ${JSON.stringify(signupChartLabels)},
            datasets: [
              {
                label: 'iOS',
                data: ${JSON.stringify(signupChartIOS)},
                backgroundColor: 'rgba(66,165,245,0.78)',
                borderRadius: 4,
                borderSkipped: false,
              },
              {
                label: 'AOS',
                data: ${JSON.stringify(signupChartAOS)},
                backgroundColor: 'rgba(102,187,106,0.78)',
                borderRadius: 4,
                borderSkipped: false,
              },
              {
                label: '전체 가입',
                data: ${JSON.stringify(signupChartTotal)},
                type: 'line',
                borderColor: '#6d4c41',
                backgroundColor: 'rgba(109,76,65,0.1)',
                borderWidth: 2,
                pointRadius: 4,
                pointBackgroundColor: '#6d4c41',
                tension: 0.3,
                yAxisID: 'y',
              }
            ]
          },
          options: {
            responsive: true,
            maintainAspectRatio: false,
            interaction: { mode: 'index', intersect: false },
            plugins: {
              tooltip: tooltipStyle,
              legend: { position: 'top', labels: { usePointStyle: true, padding: 16 } },
            },
            scales: {
              x: { stacked: true, grid: { display: false } },
              y: {
                stacked: true,
                beginAtZero: true,
                ticks: { precision: 0 },
                grid: { color: 'rgba(0,0,0,0.05)' },
              },
            },
          }
        });
          attachDrilldown(signupChart, ${JSON.stringify(signupBucketTimes)}, 'users');
        }

        const shopSalesChartEl = document.getElementById('shopSalesChart');
        if (shopSalesChartEl) {
          const shopSalesChart = new Chart(shopSalesChartEl, {
          type: 'bar',
          data: {
            labels: ${JSON.stringify(shopChartLabels)},
            datasets: [
              {
                label: '판매 수',
                data: ${JSON.stringify(shopChartPurchases)},
                backgroundColor: 'rgba(216,140,56,0.75)',
                borderRadius: 4,
                borderSkipped: false,
              },
              {
                label: '구매자 수',
                data: ${JSON.stringify(shopChartBuyers)},
                type: 'line',
                borderColor: '#0f6c5c',
                backgroundColor: 'rgba(15,108,92,0.12)',
                borderWidth: 2,
                pointRadius: 4,
                pointBackgroundColor: '#0f6c5c',
                tension: 0.3,
              },
              {
                label: '지출 골드',
                data: ${JSON.stringify(shopChartGoldSpent)},
                type: 'line',
                borderColor: '#7f4b14',
                backgroundColor: 'rgba(127,75,20,0.12)',
                borderWidth: 2,
                pointRadius: 4,
                pointBackgroundColor: '#7f4b14',
                tension: 0.3,
                yAxisID: 'y1',
              }
            ]
          },
          options: {
            responsive: true,
            maintainAspectRatio: false,
            interaction: { mode: 'index', intersect: false },
            plugins: {
              tooltip: tooltipStyle,
              legend: { position: 'top', labels: { usePointStyle: true, padding: 16 } },
            },
            scales: {
              x: { grid: { display: false } },
              y: {
                beginAtZero: true,
                ticks: { precision: 0 },
                grid: { color: 'rgba(0,0,0,0.05)' },
              },
              y1: {
                beginAtZero: true,
                position: 'right',
                ticks: { precision: 0 },
                grid: { drawOnChartArea: false },
              },
            },
          }
        });
          attachDrilldown(shopSalesChart, ${JSON.stringify(shopBucketTimes)}, 'shop');
        }

        // Payment and attendance had tables only, which is the wrong shape for
        // two series whose whole point is the trend line.
        const iapChartEl = document.getElementById('iapChart');
        if (iapChartEl) {
          const iapChart = new Chart(iapChartEl, {
            type: 'bar',
            data: {
              labels: ${JSON.stringify(iapChartLabels)},
              datasets: [
                {
                  label: '추정 매출',
                  data: ${JSON.stringify(iapChartGross)},
                  backgroundColor: 'rgba(46,139,87,0.75)',
                  borderRadius: 4,
                  borderSkipped: false,
                },
                {
                  label: '환불',
                  data: ${JSON.stringify(iapChartRefund)},
                  backgroundColor: 'rgba(192,86,63,0.7)',
                  borderRadius: 4,
                  borderSkipped: false,
                },
                {
                  label: '순매출',
                  data: ${JSON.stringify(iapChartNet)},
                  type: 'line',
                  borderColor: '#1565c0',
                  backgroundColor: 'rgba(21,101,192,0.12)',
                  borderWidth: 2,
                  pointRadius: 4,
                  pointBackgroundColor: '#1565c0',
                  tension: 0.3,
                },
              ],
            },
            options: {
              responsive: true,
              maintainAspectRatio: false,
              interaction: { mode: 'index', intersect: false },
              plugins: {
                tooltip: {
                  ...tooltipStyle,
                  callbacks: {
                    label: (ctx) => ctx.dataset.label + ': ₩' + Number(ctx.parsed.y || 0).toLocaleString(),
                  },
                },
                legend: { position: 'top', labels: { usePointStyle: true, padding: 16 } },
              },
              scales: {
                x: { grid: { display: false } },
                y: {
                  beginAtZero: true,
                  grid: { color: 'rgba(0,0,0,0.05)' },
                  ticks: { callback: (v) => '₩' + Number(v).toLocaleString() },
                },
              },
            },
          });
          attachDrilldown(iapChart, ${JSON.stringify(iapBucketTimes)}, 'payment');
        }

        const attChartEl = document.getElementById('attChart');
        if (attChartEl) {
          const attChart = new Chart(attChartEl, {
            type: 'bar',
            data: {
              labels: ${JSON.stringify(attChartLabels)},
              datasets: [
                {
                  label: '출석 인원',
                  data: ${JSON.stringify(attChartUsers)},
                  backgroundColor: 'rgba(46,139,87,0.75)',
                  borderRadius: 4,
                  borderSkipped: false,
                },
                {
                  label: '7일차 완주',
                  data: ${JSON.stringify(attChartFinales)},
                  backgroundColor: 'rgba(230,81,0,0.75)',
                  borderRadius: 4,
                  borderSkipped: false,
                },
                {
                  label: '지급 골드',
                  data: ${JSON.stringify(attChartGold)},
                  type: 'line',
                  borderColor: '#b35b19',
                  backgroundColor: 'rgba(179,91,25,0.12)',
                  borderWidth: 2,
                  pointRadius: 4,
                  pointBackgroundColor: '#b35b19',
                  tension: 0.3,
                  yAxisID: 'y1',
                },
              ],
            },
            options: {
              responsive: true,
              maintainAspectRatio: false,
              interaction: { mode: 'index', intersect: false },
              plugins: {
                tooltip: tooltipStyle,
                legend: { position: 'top', labels: { usePointStyle: true, padding: 16 } },
              },
              scales: {
                x: { grid: { display: false } },
                y: { beginAtZero: true, ticks: { precision: 0 }, grid: { color: 'rgba(0,0,0,0.05)' } },
                y1: { beginAtZero: true, position: 'right', ticks: { precision: 0 }, grid: { drawOnChartArea: false } },
              },
            },
          });
          attachDrilldown(attChart, ${JSON.stringify(attBucketTimes)}, 'attendance');
        }

        // Charts live inside collapsed <details> (display:none), so Chart.js
        // sizes them to 0 on init. Resize on first open so they render fully.
        document.querySelectorAll('details.chart-foldout').forEach((d) => {
          d.addEventListener('toggle', () => {
            if (!d.open) return;
            d.querySelectorAll('canvas').forEach((cv) => {
              const ch = Chart.getChart(cv);
              if (ch) ch.resize();
            });
          });
        });
      })();
      </script>
    `;
    return html(res, layout('통계', content, 'stats'));
  }

  // ===== Inquiries =====
  if (pathname === '/tc-backstage/inquiries' && method === 'GET') {
    const page = parseInt(url.searchParams.get('page') || '1');
    const data = await getInquiries(page, 20);
    const pendingCount = data.rows.filter(r => r.status === 'pending').length;
    const resolvedCount = data.rows.filter(r => r.status === 'resolved').length;
    const bugCount = data.rows.filter(r => r.category === 'bug').length;
    const suggestionCount = data.rows.filter(r => r.category === 'suggestion').length;

    let tableContent = '';
    if (data.rows.length > 0) {
      tableContent = `<div class="table-wrap"><table>
        <tr><th>ID</th><th>유저</th><th>분류</th><th>제목</th><th>상태</th><th>날짜</th><th></th></tr>
        ${data.rows.map(r => `<tr>
          <td>${r.id}</td>
          <td>${escapeHtml(r.user_nickname)}</td>
          <td>${categoryBadge(r.category)}</td>
          <td>${escapeHtml(r.title)}${(r.photo_keys || []).length ? ` <span title="사진 ${r.photo_keys.length}장">📷${r.photo_keys.length}</span>` : ''}</td>
          <td>${statusBadge(r.status)}</td>
          <td>${formatDate(r.created_at)}</td>
          <td><a href="/tc-backstage/inquiries/${r.id}" class="btn btn-secondary">보기</a></td>
        </tr>`).join('')}
      </table></div>
      ${pagination(data.page, data.total, data.limit, '/tc-backstage/inquiries')}`;
    } else {
      tableContent = '<div class="empty">문의 없음</div>';
    }

    const content = `
      ${pageHeader('문의', '최근 접수된 문의를 우선순위 중심으로 살펴볼 수 있도록 상태와 카테고리 분포를 먼저 보여줍니다.')}
      ${summaryStrip([
        { label: '현재 페이지 건수', value: formatNumber(data.rows.length), meta: `전체 ${formatNumber(data.total)}건` },
        { label: '대기', value: formatNumber(pendingCount), valueColor: '#c67b2b', meta: '즉시 확인 필요' },
        { label: '처리 완료', value: formatNumber(resolvedCount), valueColor: '#2e8b57' },
        { label: '버그 문의', value: formatNumber(bugCount), meta: `건의 ${formatNumber(suggestionCount)}건` }
      ])}
      <div class="card">${tableContent}</div>
    `;
    return html(res, layout('문의', content, 'inquiries'));
  }

  // Inquiry detail
  const inquiryMatch = pathname.match(/^\/tc-backstage\/inquiries\/(\d+)$/);
  if (inquiryMatch && method === 'GET') {
    const inquiry = await getInquiryById(parseInt(inquiryMatch[1]));
    if (!inquiry) return html(res, layout('찾을 수 없음', '<div class="empty">문의를 찾을 수 없습니다</div>', 'inquiries'), 404);

    const content = `
      <h1 class="page-title">문의 #${inquiry.id}</h1>
      <div class="card">
        <div class="detail-grid">
          <div class="label">유저</div><div class="value"><a href="/tc-backstage/users/${encodeURIComponent(inquiry.user_nickname)}">${escapeHtml(inquiry.user_nickname)}</a></div>
          <div class="label">분류</div><div class="value">${categoryBadge(inquiry.category)}</div>
          <div class="label">상태</div><div class="value">${statusBadge(inquiry.status)}</div>
          <div class="label">제목</div><div class="value">${escapeHtml(inquiry.title)}</div>
          <div class="label">내용</div><div class="value" style="white-space:pre-wrap">${escapeHtml(inquiry.content)}</div>
          ${(inquiry.photo_keys || []).length ? `<div class="label">첨부 사진</div><div class="value" style="display:flex;flex-wrap:wrap;gap:10px">${inquiry.photo_keys.map((k) => {
            const u = escapeHtml(minioClient.publicUrl(k));
            return `<a href="${u}" target="_blank" rel="noopener"><img src="${u}" alt="" loading="lazy" style="width:160px;max-width:100%;height:160px;object-fit:cover;border-radius:12px;border:2.5px solid var(--ink)"></a>`;
          }).join('')}</div>` : ''}
          <div class="label">작성일</div><div class="value">${formatDate(inquiry.created_at)}</div>
          ${inquiry.resolved_at ? `<div class="label">처리일</div><div class="value">${formatDate(inquiry.resolved_at)}</div>` : ''}
          ${inquiry.admin_note ? `<div class="label">관리자 메모</div><div class="value" style="white-space:pre-wrap">${escapeHtml(inquiry.admin_note)}</div>` : ''}
        </div>
        ${inquiry.status === 'pending' ? `
        <form method="POST" action="/tc-backstage/inquiries/${inquiry.id}/resolve" style="margin-top:16px">
          <textarea name="admin_note" rows="3" placeholder="관리자 메모 (선택)"></textarea>
          <div style="margin-top:8px"><button type="submit" class="btn btn-success">처리 완료</button></div>
        </form>` : ''}
      </div>
      <a href="/tc-backstage/inquiries" class="btn btn-secondary">목록으로</a>
    `;
    return html(res, layout(`Inquiry #${inquiry.id}`, content, 'inquiries'));
  }

  // Resolve inquiry
  const resolveMatch = pathname.match(/^\/tc-backstage\/inquiries\/(\d+)\/resolve$/);
  if (resolveMatch && method === 'POST') {
    const body = await parseBody(req);
    const resolved = await resolveInquiry(parseInt(resolveMatch[1]), body.admin_note || '');
    if (resolved && resolved.success && resolved.inquiry && sendPushNotification) {
      const targetNickname = resolved.inquiry.user_nickname;
      const user = await getUserDetail(targetNickname);
      if (user && user.fcm_token && user.push_enabled !== false) {
        const title = '문의 답변이 도착했어요';
        const inquiryTitle = resolved.inquiry.title || '';
        const message = inquiryTitle ? `제목: ${inquiryTitle}` : '앱에서 확인해주세요.';
        await sendPushNotification(user.fcm_token, title, message,
          { event: 'inquiry_reply', nickname: targetNickname,
            actor: sessionInfo.session.username || 'admin' });
      }
    }
    return redirect(res, `/tc-backstage/inquiries/${resolveMatch[1]}`);
  }

  // ===== Reports (grouped by reported_nickname + room_id) =====
  // Every profile photo on display. Report-driven moderation only ever sees
  // what somebody complained about; this is for looking before anyone does.
  if (pathname === '/tc-backstage/filler-rooms' && method === 'POST') {
    const body = await parseBody(req);
    if (body.action === 'dismantle') {
      const result = fillerRooms.dismantle(body.roomId || '');
      if (!result.success) console.warn('[admin] filler dismantle:', result.message);
    } else if (body.action === 'spectators') {
      const result = fillerRooms.setAllowSpectators(
        body.roomId || '',
        body.allow === '1',
      );
      if (!result.success) console.warn('[admin] filler spectators:', result.message);
    } else {
      // 마이티 5/6, 스컬킹 2~6 처럼 인원 옵션이 있는 게임은 select 값을
      // gameType + maxPlayers 로 분리한다.
      let gameType = body.gameType || 'tichu';
      let maxPlayers;
      if (gameType === 'mighty_6') {
        gameType = 'mighty';
        maxPlayers = 6;
      } else if (gameType.startsWith('skull_king_')) {
        const parsed = parseInt(gameType.split('_').pop(), 10);
        gameType = 'skull_king';
        maxPlayers = parsed;
      } else if (gameType.startsWith('love_letter_')) {
        const parsed = parseInt(gameType.split('_').pop(), 10);
        gameType = 'love_letter';
        maxPlayers = parsed;
      }
      const result = fillerRooms.create({
        nickname: body.nickname || '',
        gameType,
        botSpeed: body.botSpeed || 'normal',
        roomName: body.roomName || '',
        allowSpectators: body.allowSpectators !== '0',
        password: body.password || '',
        maxPlayers,
        botTichuMode: body.botTichuMode || null,
      });
      if (!result.success) {
        return html(res, layout('봇방', `
          <h1 class="page-title">봇방</h1>
          <div class="empty" style="color:#c62828">추가 실패: ${escapeHtml(result.message)}</div>
          <a class="btn btn-secondary" href="/tc-backstage/filler-rooms">돌아가기</a>
        `, 'filler-rooms'));
      }
    }
    return redirect(res, '/tc-backstage/filler-rooms');
  }

  if (pathname === '/tc-backstage/filler-rooms' && method === 'GET') {
    const rows = fillerRooms.list();
    const GAME_LABEL = {
      tichu: '티츄',
      skull_king: '스컬킹',
      love_letter: '러브레터',
      mighty: '마이티',
    };
    const SPEED_LABEL = { fast: '빠름', normal: '보통', slow: '느림' };

    const list = rows.map((r) => `
      <tr>
        <td><strong>${escapeHtml(r.nickname)}</strong>${r.isPrivate ? ' <span title="비공개 방">🔒</span>' : ''}</td>
        <td>${escapeHtml(GAME_LABEL[r.gameType] || r.gameType)}${
          r.botTichuMode
            ? ` <span class="badge" style="background:#ede7f6;color:#5e35b1">${r.botTichuMode === 'large' ? '라지티츄' : '스몰티츄'}</span>`
            : ''
        }</td>
        <td>${escapeHtml(SPEED_LABEL[r.botSpeed] || r.botSpeed)}</td>
        <td>${r.inGame ? `<span class="badge" style="background:#e8f5e9;color:#2e7d32">게임 중</span> <span class="muted">${escapeHtml(String(r.phase || ''))}</span>` : '<span class="badge">대기</span>'}</td>
        <td>
          <form method="POST" action="/tc-backstage/filler-rooms" style="margin:0">
            <input type="hidden" name="action" value="spectators">
            <input type="hidden" name="roomId" value="${escapeHtml(r.roomId)}">
            <input type="hidden" name="allow" value="${r.allowSpectators ? '0' : '1'}">
            <button type="submit" class="btn btn-secondary"
                    title="${r.allowSpectators ? '관전을 막습니다' : '관전을 허용합니다'}">
              ${r.allowSpectators
                ? '<span style="color:#2e7d32">허용</span>'
                : '<span style="color:#c62828">차단</span>'}
            </button>
          </form>
        </td>
        <td>${r.spectators}</td>
        <td class="muted">${formatDate(new Date(r.createdAt))}</td>
        <td>
          <form method="POST" action="/tc-backstage/filler-rooms" style="margin:0"
                onsubmit="return confirm('${jsEscape(r.nickname)} 봇방을 해체하시겠습니까?')">
            <input type="hidden" name="action" value="dismantle">
            <input type="hidden" name="roomId" value="${escapeHtml(r.roomId)}">
            <button type="submit" class="btn btn-secondary" style="color:#c62828;border-color:#f0c0c0">해체</button>
          </form>
        </td>
      </tr>`).join('');

    const content = `
      <h1 class="page-title">봇방 (${rows.length})</h1>
      <div class="muted" style="margin-bottom:12px">
        모든 좌석이 채워진 방을 만들어 방 목록에 노출합니다. 자리에 앉을 수는 없고, 해체할
        때까지 스스로 게임을 반복합니다. 실제 유저가 없는 방이므로 전적·랭킹에는 아무것도
        기록되지 않습니다. 서버를 재시작하면 사라지니 다시 추가해야 합니다.<br>
        관전 열의 버튼을 누르면 허용/차단이 즉시 바뀝니다(이미 보고 있는 사람은 그대로
        남고, 새로 들어오려는 사람만 막힙니다). 차단하면 방 목록에서 관전 버튼도 사라집니다.<br>
        비밀번호를 넣으면 비공개 방이 됩니다. 관전에도 같은 비밀번호를 물어보므로,
        아는 사람만 들여다볼 수 있는 방이 됩니다.
      </div>

      <div class="card" style="margin-bottom:16px">
        <form method="POST" action="/tc-backstage/filler-rooms"
              style="display:flex;gap:8px;flex-wrap:wrap;align-items:flex-end">
          <label style="display:flex;flex-direction:column;gap:4px">
            <span class="muted" style="font-size:12px">닉네임 (2~10자)</span>
            <input name="nickname" required maxlength="10" placeholder="예: 티츄지기"
                   style="padding:8px;border:1px solid #ddd;border-radius:8px">
          </label>
          <label style="display:flex;flex-direction:column;gap:4px">
            <span class="muted" style="font-size:12px">방 이름 (비우면 닉네임)</span>
            <input name="roomName" maxlength="20" placeholder="예: 구경하세요"
                   style="padding:8px;border:1px solid #ddd;border-radius:8px">
          </label>
          <label style="display:flex;flex-direction:column;gap:4px">
            <span class="muted" style="font-size:12px">게임</span>
            <select name="gameType" style="padding:8px;border:1px solid #ddd;border-radius:8px">
              <option value="tichu">티츄 (4인)</option>
              <option value="skull_king_2">스컬킹 (2인)</option>
              <option value="skull_king_3">스컬킹 (3인)</option>
              <option value="skull_king_4">스컬킹 (4인)</option>
              <option value="skull_king_5">스컬킹 (5인)</option>
              <option value="skull_king">스컬킹 (6인)</option>
              <option value="love_letter_2">러브레터 (2인)</option>
              <option value="love_letter_3">러브레터 (3인)</option>
              <option value="love_letter">러브레터 (4인)</option>
              <option value="mighty">마이티 (5인)</option>
              <option value="mighty_6">마이티 (6인)</option>
            </select>
          </label>
          <label style="display:flex;flex-direction:column;gap:4px">
            <span class="muted" style="font-size:12px">티츄 선언 (티츄 방만)</span>
            <select name="botTichuMode" style="padding:8px;border:1px solid #ddd;border-radius:8px">
              <option value="">안 함 (기본)</option>
              <option value="large">라지티츄 — 봇 전원</option>
              <option value="small">스몰티츄 — 봇 전원</option>
            </select>
          </label>
          <label style="display:flex;flex-direction:column;gap:4px">
            <span class="muted" style="font-size:12px">봇 속도</span>
            <select name="botSpeed" style="padding:8px;border:1px solid #ddd;border-radius:8px">
              <option value="slow">느림</option>
              <option value="normal" selected>보통</option>
              <option value="fast">빠름</option>
            </select>
          </label>
          <label style="display:flex;flex-direction:column;gap:4px">
            <span class="muted" style="font-size:12px">관전</span>
            <select name="allowSpectators" style="padding:8px;border:1px solid #ddd;border-radius:8px">
              <option value="1" selected>허용</option>
              <option value="0">차단</option>
            </select>
          </label>
          <label style="display:flex;flex-direction:column;gap:4px">
            <span class="muted" style="font-size:12px">비밀번호 (비우면 공개)</span>
            <input name="password" maxlength="20" placeholder="예: 1234"
                   style="padding:8px;border:1px solid #ddd;border-radius:8px">
          </label>
          <button type="submit" class="btn">추가</button>
        </form>
      </div>

      ${rows.length === 0
        ? '<div class="empty">돌아가는 봇방이 없습니다</div>'
        : `<div class="table-responsive"><table class="table">
             <thead><tr><th>닉네임</th><th>게임</th><th>봇 속도</th><th>상태</th><th>관전</th><th>관전자</th><th>생성</th><th></th></tr></thead>
             <tbody>${list}</tbody>
           </table></div>`}
    `;
    return html(res, layout('봇방', content, 'filler-rooms'));
  }

  if (pathname === '/tc-backstage/profile-photos' && method === 'GET') {
    const page = Math.max(1, parseInt(url.searchParams.get('page'), 10) || 1);
    const LIMIT = 24;
    const data = await listActiveProfilePhotos({ page, limit: LIMIT });
    const back = `/tc-backstage/profile-photos${page > 1 ? `?page=${page}` : ''}`;

    const cards = data.photos.map((p) => {
      const photoUrl = minioClient.publicUrl(p.profile_photo_key);
      const reports = parseInt(p.report_count, 10) || 0;
      const userUrl = `/tc-backstage/users/${encodeURIComponent(p.nickname)}`;
      return `
      <div style="border:1px solid #e8e8e8;border-radius:12px;overflow:hidden;background:#fff">
        <a href="${escapeHtml(photoUrl)}" target="_blank" rel="noopener">
          <img src="${escapeHtml(photoUrl)}" alt="" loading="lazy"
               style="width:100%;aspect-ratio:1;object-fit:cover;display:block;background:#f4f4f4">
        </a>
        <div style="padding:10px">
          <div style="display:flex;align-items:center;gap:6px;margin-bottom:4px">
            <a href="${userUrl}" style="font-weight:700;overflow:hidden;text-overflow:ellipsis;white-space:nowrap">${escapeHtml(p.nickname)}</a>
            ${reports > 0 ? `<span class="badge" style="background:#ffebee;color:#c62828">신고 ${reports}</span>` : ''}
          </div>
          <div class="muted" style="font-size:11px">만료 ${p.profile_photo_expires_at ? formatDate(p.profile_photo_expires_at) : '무기한'}</div>
          <form method="POST" action="/tc-backstage/users/${encodeURIComponent(p.nickname)}/clear-photo?back=${encodeURIComponent(back)}"
                style="margin-top:8px"
                onsubmit="return confirm('${jsEscape(p.nickname)} 유저의 프로필 사진을 강제 삭제하시겠습니까? (남은 이용권은 유지되어 재업로드 가능)')">
            <button type="submit" class="btn btn-secondary" style="width:100%;color:#c62828;border-color:#f0c0c0">삭제</button>
          </form>
        </div>
      </div>`;
    }).join('');

    const content = `
      <h1 class="page-title">프로필 사진 (${formatNumber(data.total)})</h1>
      <div class="muted" style="margin-bottom:12px">
        신고 여부와 무관하게 현재 노출 중인 사진을 모두 보여줍니다. 신고가 있는 유저가 먼저,
        그다음 만료가 임박한 순입니다. 이미지를 누르면 원본이 열립니다.
      </div>
      ${data.photos.length === 0
        ? '<div class="empty">노출 중인 프로필 사진이 없습니다</div>'
        : `<div style="display:grid;grid-template-columns:repeat(auto-fill,minmax(160px,1fr));gap:12px">${cards}</div>`}
      ${pagination(data.page, data.total, data.limit, '/tc-backstage/profile-photos')}
      <div class="card" style="margin-top:16px">
        <h3>만료 사진 정리</h3>
        <div style="font-size:12.5px;color:var(--muted);line-height:1.6;margin-bottom:10px">
          사진권이 끝난 사람의 사진을 내리고 저장소에서도 지웁니다. 평소에는
          <b>한 시간마다</b> 저절로 돕니다 — 이 버튼은 기다리지 않고 지금 돌리는 용도입니다.
          접속 중인 사람은 자리에서도 바로 기본 아바타로 바뀝니다.
        </div>
        <form method="POST" action="/tc-backstage/profile-photos/sweep">
          <button class="btn btn-secondary">지금 정리</button>
        </form>
      </div>
    `;
    return html(res, layout('프로필 사진', content, 'profile-photos'));
  }

  if (pathname === '/tc-backstage/profile-photos/sweep' && method === 'POST') {
    const r = cleanupExpiredProfilePhotos
      ? await cleanupExpiredProfilePhotos()
      : null;
    const msg = !r
      ? '정리 기능을 쓸 수 없습니다 (스토리지 미설정).'
      : `${formatNumber(r.cleared || 0)}건 정리했습니다.`;
    return redirect(res, '/tc-backstage/profile-photos?msg=' + encodeURIComponent(msg));
  }

  if (pathname === '/tc-backstage/photo-rejections' && method === 'GET') {
    const page = Math.max(1, parseInt(url.searchParams.get('page'), 10) || 1);
    const LIMIT = 24;
    const data = await getPhotoRejections({ page, limit: LIMIT });
    const back = `/tc-backstage/photo-rejections${page > 1 ? `?page=${page}` : ''}`;

    // Vision's five-step scale, worst first — same order visionSafeSearch.js
    // ranks by, so a glance at the badge row tells you what actually tripped it.
    const SCORE_COLOR = {
      VERY_LIKELY: '#c62828', LIKELY: '#e65100', POSSIBLE: '#f9a825',
      UNLIKELY: '#9e9e9e', VERY_UNLIKELY: '#9e9e9e', UNKNOWN: '#9e9e9e',
    };
    const scoreBadge = (label, value) => {
      if (!value) return '';
      const color = SCORE_COLOR[value] || '#9e9e9e';
      return `<span class="badge" style="background:${color}1a;color:${color};margin-right:4px">${label} ${value}</span>`;
    };

    const cards = data.rejections.map((r) => {
      const photoUrl = minioClient.publicUrl(r.image_key);
      const userUrl = `/tc-backstage/users/${encodeURIComponent(r.nickname)}`;
      return `
      <div style="border:1px solid #e8e8e8;border-radius:12px;overflow:hidden;background:#fff">
        <a href="${escapeHtml(photoUrl)}" target="_blank" rel="noopener">
          <img src="${escapeHtml(photoUrl)}" alt="" loading="lazy"
               style="width:100%;aspect-ratio:1;object-fit:cover;display:block;background:#f4f4f4">
        </a>
        <div style="padding:10px">
          <div style="display:flex;align-items:center;gap:6px;margin-bottom:6px">
            <a href="${userUrl}" style="font-weight:700;overflow:hidden;text-overflow:ellipsis;white-space:nowrap">${escapeHtml(r.nickname)}</a>
            ${r.worst ? `<span class="badge" style="background:#ffebee;color:#c62828">worst: ${escapeHtml(r.worst)}</span>` : ''}
          </div>
          <div style="margin-bottom:6px">
            ${scoreBadge('adult', r.adult_score)}
            ${scoreBadge('racy', r.racy_score)}
            ${scoreBadge('violence', r.violence_score)}
          </div>
          ${r.labels ? `<div class="muted" style="font-size:11px;margin-bottom:4px">라벨: ${escapeHtml(r.labels)}</div>` : ''}
          <div class="muted" style="font-size:11px">${formatDate(r.created_at)}</div>
          <form method="POST" action="/tc-backstage/photo-rejections/${r.id}/delete?back=${encodeURIComponent(back)}"
                style="margin-top:8px"
                onsubmit="return confirm('이 리젝 기록과 이미지를 삭제하시겠습니까?')">
            <button type="submit" class="btn btn-secondary" style="width:100%;color:#c62828;border-color:#f0c0c0">삭제</button>
          </form>
        </div>
      </div>`;
    }).join('');

    const content = `
      <h1 class="page-title">리젝 사진 (${formatNumber(data.total)})</h1>
      <div class="muted" style="margin-bottom:12px">
        업로드 시 SafeSearch 스크리닝에서 거부된 사진입니다. 유저에게는 노출된 적 없고,
        여기서만 사유(worst)와 점수를 함께 볼 수 있습니다. 최신순입니다.
      </div>
      ${data.rejections.length === 0
        ? '<div class="empty">리젝된 사진이 없습니다</div>'
        : `<div style="display:grid;grid-template-columns:repeat(auto-fill,minmax(160px,1fr));gap:12px">${cards}</div>`}
      ${pagination(data.page, data.total, data.limit, '/tc-backstage/photo-rejections')}
    `;
    return html(res, layout('리젝 사진', content, 'photo-rejections'));
  }

  const deleteRejectionMatch = pathname.match(/^\/tc-backstage\/photo-rejections\/(\d+)\/delete$/);
  if (deleteRejectionMatch && method === 'POST') {
    const id = parseInt(deleteRejectionMatch[1], 10);
    const result = await deletePhotoRejection(id);
    // Never shown to a player and no report system tracks it, unlike an
    // active profile photo — nothing else could still need this object.
    if (result.success && result.imageKey) {
      minioClient.deleteProfilePhoto(result.imageKey); // best-effort, don't await
    }
    const back = url.searchParams.get('back') || '/tc-backstage/photo-rejections';
    return redirect(res, back);
  }

  if (pathname === '/tc-backstage/reports' && method === 'GET') {
    const page = parseInt(url.searchParams.get('page') || '1');
    // 전체 누적만 보면 오래 쓴 계정이 위로 올라온다. "요즘 문제가 되는
    // 사람" 은 기간을 좁혀야 보인다.
    const REPORTED_RANGES = [
      ['7', '최근 7일'], ['30', '최근 30일'], ['all', '전체'],
    ];
    const rawRange = url.searchParams.get('range');
    const range = REPORTED_RANGES.some(([k]) => k === rawRange) ? rawRange : '30';
    const reportedDays = range === 'all' ? null : parseInt(range, 10);
    const reportedRangeLinks = REPORTED_RANGES.map(([k, label]) => {
      const href = `/tc-backstage/reports?range=${k}${page > 1 ? `&page=${page}` : ''}`;
      return `<a class="preset${k === range ? ' active' : ''}" href="${href}">${label}</a>`;
    }).join('');
    const data = await getReports(page, 20);
    const pendingGroups = data.rows.filter(r => r.group_status === 'pending').length;
    const reviewedGroups = data.rows.filter(r => r.group_status === 'reviewed').length;
    const totalReportsInPage = data.rows.reduce((sum, r) => sum + (parseInt(r.report_count) || 0), 0);
    const repeatedTargets = data.rows.filter(r => (parseInt(r.report_count) || 0) >= 2).length;

    let tableContent = '';
    if (data.rows.length > 0) {
      tableContent = `<div class="table-wrap"><table>
        <tr><th>피신고자</th><th>방</th><th>신고자</th><th>신고수</th><th>상태</th><th>최근</th><th></th></tr>
        ${data.rows.map(r => {
          const cnt = parseInt(r.report_count) || 1;
          const cntBadge = cnt >= 2
            ? `<span class="badge" style="background:#ffebee;color:#c62828;font-weight:700">${cnt}</span>`
            : `<span>${cnt}</span>`;
          const reporters = (r.reporters || []).map(n => escapeHtml(n)).join(', ');
          const detailUrl = `/tc-backstage/reports/group?target=${encodeURIComponent(r.reported_nickname)}&room=${encodeURIComponent(r.room_id || '')}`;
          return `<tr>
          <td><a href="/tc-backstage/users/${encodeURIComponent(r.reported_nickname)}">${escapeHtml(r.reported_nickname)}</a></td>
          <td>${escapeHtml(r.room_id) || '-'}</td>
          <td>${reporters}</td>
          <td>${cntBadge}</td>
          <td>${statusBadge(r.group_status)}</td>
          <td>${formatDate(r.latest_date)}</td>
          <td><a href="${detailUrl}" class="btn btn-secondary">보기</a></td>
        </tr>`;
        }).join('')}
      </table></div>
      ${pagination(data.page, data.total, data.limit, '/tc-backstage/reports')}`;
    } else {
      tableContent = '<div class="empty">신고 없음</div>';
    }

    // 사람 기준 누적.
    //
    // 위 목록은 (대상, 방) 단위라서, 같은 사람이 여러 방에서 신고받으면
    // 행이 흩어진다. 한 방에서 세 번 신고받은 사람과 열 방에서 한 번씩
    // 신고받은 사람은 전혀 다른데, 그 목록만 보면 후자가 더 얌전해 보인다.
    const topReported = await getTopReportedUsers(10, reportedDays);
    const topReportedTable = topReported.length > 0
      ? `<div class="table-wrap"><table>
          <tr><th>#</th><th>닉네임</th><th>받은 신고</th><th>신고한 사람</th><th>방</th><th>미처리</th><th>최근</th></tr>
          ${topReported.map((r, i) => `<tr>
            <td style="text-align:center;color:#888">${i + 1}</td>
            <td><a href="/tc-backstage/users/${encodeURIComponent(r.nickname)}">${escapeHtml(r.nickname)}</a>${r.is_deleted ? ' <span class="badge" style="background:#ffebee;color:#c62828">탈퇴</span>' : ''}</td>
            <td style="font-weight:800;color:${r.reports >= 5 ? '#c62828' : '#333'}">${formatNumber(r.reports)}</td>
            <td>${formatNumber(r.reporters)}명</td>
            <td>${formatNumber(r.rooms)}곳</td>
            <td style="color:${r.pending > 0 ? '#c0563f' : '#999'}">${formatNumber(r.pending)}</td>
            <td>${formatDate(r.latest)}</td>
          </tr>`).join('')}
        </table></div>`
      : '<div class="empty">신고 없음</div>';

    const content = `
      ${pageHeader('신고', '신고는 대상 유저와 방 기준으로 묶어서 보여주며, 반복 신고와 대기 상태를 먼저 파악할 수 있게 구성했습니다.')}
      ${summaryStrip([
        { label: '그룹 수', value: formatNumber(data.rows.length), meta: `전체 ${formatNumber(data.total)}그룹` },
        { label: '대기 그룹', value: formatNumber(pendingGroups), valueColor: '#c0563f' },
        { label: '검토 중', value: formatNumber(reviewedGroups), valueColor: '#2878b8' },
        { label: '중복 신고 대상', value: formatNumber(repeatedTargets), meta: `현재 페이지 신고 합계 ${formatNumber(totalReportsInPage)}건` }
      ])}
      <div class="card">
        <div class="dash-head">
          <h2>신고 많이 받은 유저</h2>
          <span class="hint">사람 기준 누적 · 아래 목록은 방 기준입니다</span>
        </div>
        <div class="preset-bar" style="margin-top:0;margin-bottom:12px">${reportedRangeLinks}</div>
        ${topReportedTable}
      </div>
      <div class="card">${tableContent}</div>
    `;
    return html(res, layout('신고', content, 'reports'));
  }

  // Report group detail
  if (pathname === '/tc-backstage/reports/group' && method === 'GET') {
    const target = url.searchParams.get('target') || '';
    const roomId = url.searchParams.get('room') || '';
    if (!target) return html(res, layout('찾을 수 없음', '<div class="empty">신고를 찾을 수 없습니다</div>', 'reports'), 404);

    const reports = await getReportGroup(target, roomId);
    if (reports.length === 0) return html(res, layout('찾을 수 없음', '<div class="empty">신고를 찾을 수 없습니다</div>', 'reports'), 404);

    // The photo is the thing most UGC reports are actually about, so put it on
    // this screen instead of making a moderator go find the user page.
    //
    // Two images can be relevant now: the SNAPSHOT taken when the report was
    // filed (kept in storage as evidence even if the owner deleted or replaced
    // it) and the CURRENT photo, which may be a different, newer upload that
    // the reporter can see again. Show both when they differ.
    let photoHtml = '';
    try {
      const reported = await getUserDetail(target);
      const photoActive = reported
        && reported.profile_photo_status === 'active'
        && reported.profile_photo_key
        && (!reported.profile_photo_expires_at
            || new Date(reported.profile_photo_expires_at) > new Date());
      const currentKey = photoActive ? reported.profile_photo_key : null;
      const snapKeys = [
        ...new Set(reports.map((r) => r.reported_photo_key).filter(Boolean)),
      ];
      const back = `/tc-backstage/reports/group?target=${encodeURIComponent(target)}&room=${encodeURIComponent(roomId)}`;
      const img = (key, label, note) => `
        <div style="text-align:center">
          <img src="${escapeHtml(minioClient.publicUrl(key))}" alt="${escapeHtml(label)}"
               style="width:120px;height:120px;border-radius:12px;object-fit:cover;border:1px solid #eee">
          <div style="font-size:12px;color:#666;margin-top:4px">${escapeHtml(label)}</div>
          ${note ? `<div style="font-size:11px;color:#999">${escapeHtml(note)}</div>` : ''}
        </div>`;

      const pieces = [];
      for (const key of snapKeys) {
        pieces.push(img(
          key,
          '신고된 사진',
          key === currentKey ? '현재도 이 사진' : '보존된 증거 (현재는 교체/삭제됨)',
        ));
      }
      if (currentKey && !snapKeys.includes(currentKey)) {
        pieces.push(img(currentKey, '현재 사진', '신고 이후 새로 올린 사진 — 신고자에게 보입니다'));
      }

      if (pieces.length > 0) {
        const clearBtn = currentKey ? `
          <form method="POST" action="/tc-backstage/users/${encodeURIComponent(target)}/clear-photo?back=${encodeURIComponent(back)}" style="margin-left:auto"
            onsubmit="return confirm('${jsEscape(target)} 유저의 현재 프로필 사진을 강제 삭제하시겠습니까? (남은 이용권은 유지되어 재업로드 가능)')">
            <button type="submit" class="btn btn-secondary" style="color:#c62828;border-color:#f0c0c0">현재 사진 강제 삭제</button>
          </form>` : '';
        photoHtml = `
        <h3 style="margin-top:16px">프로필 사진</h3>
        <div style="display:flex;align-items:flex-start;gap:16px;flex-wrap:wrap">
          ${pieces.join('')}
          ${clearBtn}
        </div>`;
      } else {
        photoHtml = '<h3 style="margin-top:16px">프로필 사진</h3><div style="color:#888">설정된 프로필 사진 없음</div>';
      }
    } catch (e) {
      photoHtml = '<h3 style="margin-top:16px">프로필 사진</h3><div style="color:#888">조회 실패</div>';
    }

    const groupStatus = reports.some(r => r.status === 'pending') ? 'pending'
      : reports.some(r => r.status === 'reviewed') ? 'reviewed' : 'resolved';

    // Parse chat context from first report that has it
    let chatHtml = '';
    const reportWithChat = reports.find(r => r.chat_context);
    if (reportWithChat) {
      try {
        const chatMessages = JSON.parse(reportWithChat.chat_context);
        if (Array.isArray(chatMessages) && chatMessages.length > 0) {
          chatHtml = `<div class="chat-log">${chatMessages.map(m =>
            `<div class="chat-msg"><span class="sender">${escapeHtml(m.sender || m.nickname)}:</span> <span class="text">${escapeHtml(m.message)}</span></div>`
          ).join('')}</div>`;
        }
      } catch (e) {
        chatHtml = `<div class="chat-log"><pre>${escapeHtml(reportWithChat.chat_context)}</pre></div>`;
      }
    }

    // Individual reports list
    const reportsHtml = reports.map(r => `
      <div style="border:1px solid #eee;border-radius:8px;padding:12px;margin-bottom:8px">
        <div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:6px">
          <strong><a href="/tc-backstage/users/${encodeURIComponent(r.reporter_nickname)}">${escapeHtml(r.reporter_nickname)}</a></strong>
          <span style="color:#888;font-size:12px">${formatDate(r.created_at)}</span>
        </div>
        <div style="color:#555;font-size:14px;white-space:pre-wrap">${escapeHtml(r.reason)}</div>
      </div>
    `).join('');

    const formUrl = `/tc-backstage/reports/group/status?target=${encodeURIComponent(target)}&room=${encodeURIComponent(roomId)}`;

    const content = `
      <h1 class="page-title">${escapeHtml(target)} 신고 (${reports.length}건)</h1>
      <div class="card">
        <div class="detail-grid">
          <div class="label">피신고자</div><div class="value"><a href="/tc-backstage/users/${encodeURIComponent(target)}">${escapeHtml(target)}</a></div>
          <div class="label">방 ID</div><div class="value">${escapeHtml(roomId) || '-'}</div>
          <div class="label">상태</div><div class="value">${statusBadge(groupStatus)}</div>
          <div class="label">신고 수</div><div class="value"><strong>${reports.length}</strong>건</div>
        </div>
        ${photoHtml}
        <h3 style="margin-top:16px">신고자 목록</h3>
        ${reportsHtml}
        ${chatHtml ? `<h3 style="margin-top:16px">채팅 내역</h3>${chatHtml}` : ''}
        ${groupStatus !== 'resolved' ? `
        <form method="POST" action="${formUrl}" style="margin-top:16px">
          <select name="status" style="padding:8px;border-radius:8px;border:1px solid #ddd;font-size:14px">
            <option value="reviewed" ${groupStatus === 'reviewed' ? 'selected' : ''}>검토됨</option>
            <option value="resolved">처리됨</option>
          </select>
          <button type="submit" class="btn btn-primary" style="margin-left:8px">상태 변경</button>
        </form>` : ''}
      </div>
      <a href="/tc-backstage/reports" class="btn btn-secondary">목록으로</a>
    `;
    return html(res, layout(`신고: ${escapeHtml(target)}`, content, 'reports'));
  }

  // Update report group status
  if (pathname === '/tc-backstage/reports/group/status' && method === 'POST') {
    const target = url.searchParams.get('target') || '';
    const roomId = url.searchParams.get('room') || '';
    const body = await parseBody(req);
    const validStatuses = ['pending', 'reviewed', 'resolved'];
    if (target && validStatuses.includes(body.status)) {
      await updateReportGroupStatus(target, roomId, body.status);
    }
    return redirect(res, `/tc-backstage/reports/group?target=${encodeURIComponent(target)}&room=${encodeURIComponent(roomId)}`);
  }

  // ===== Users =====
  if (pathname === '/tc-backstage/users' && method === 'GET') {
    const search = url.searchParams.get('q') || '';
    const page = parseInt(url.searchParams.get('page') || '1');
    const sort = url.searchParams.get('sort') || 'joined_desc';
    const minRating = url.searchParams.get('minRating') || '';
    const minGames = url.searchParams.get('minGames') || '';
    const minLeaves = url.searchParams.get('minLeaves') || '';
    const platform = ['ios', 'android', 'web'].includes((url.searchParams.get('platform') || '').toLowerCase())
      ? (url.searchParams.get('platform') || '').toLowerCase()
      : '';
    const ipQuery = url.searchParams.get('ip') || '';
    const appVersion = url.searchParams.get('ver') || '';
    const data = await getUsers(search, page, 20, { sort, minRating, minGames, minLeaves, platform, ipQuery , appVersion });
    const tokenBalances = await missions.getBalances(data.rows.map((u) => u.nickname));
    const adminCount = data.rows.filter(u => u.is_admin && !u.is_deleted).length;
    const deletedCount = data.rows.filter(u => u.is_deleted).length;
    const highRiskUsers = data.rows.filter(u => (u.leave_count || 0) >= 3).length;
    const avgRating = data.rows.length > 0 ? Math.round(data.rows.reduce((sum, u) => sum + (parseInt(u.rating) || 0), 0) / data.rows.length) : 0;

    // Build query string for pagination links
    const qs = new URLSearchParams();
    if (search) qs.set('q', search);
    if (sort && sort !== 'joined_desc') qs.set('sort', sort);
    if (minRating) qs.set('minRating', minRating);
    if (minGames) qs.set('minGames', minGames);
    if (minLeaves) qs.set('minLeaves', minLeaves);
    if (platform) qs.set('platform', platform);
    if (ipQuery) qs.set('ip', ipQuery);
    if (appVersion) qs.set('ver', appVersion);
    const qsStr = qs.toString();
    const paginationBase = `/tc-backstage/users${qsStr ? '?' + qsStr : ''}`;

    // 실제로 들어와 있는 앱 버전만 고르게 한다. 릴리스마다 목록을 손대지
    // 않아도 되고, 없는 버전을 골라 빈 표를 보는 일도 없다.
    const versionsInUse = await getAppVersionsInUse();

    // 정렬은 표 머리를 눌러서 한다.
    //
    // 예전에는 드롭다운 하나에 아홉 가지가 들어 있었다. "레벨순으로 보고
    // 싶다" 는 생각과 "필터 상자를 열어 항목을 찾는다" 사이가 멀었고,
    // 드롭다운에 없는 기준(닉네임, 앱 버전)은 아예 볼 수가 없었다. 지금은
    // 보고 싶은 열을 누르면 되고, 같은 열을 다시 누르면 방향이 뒤집힌다.
    const sortHeader = (label, key, { hideSm = false } = {}) => {
      const desc = `${key}_desc`;
      const asc = `${key}_asc`;
      const active = sort === desc || sort === asc;
      // 처음 누르면 내림차순. 순위표는 큰 값부터 보는 게 기본이다.
      const next = sort === desc ? asc : desc;
      const arrow = !active ? '<span style="color:#ccc">↕</span>' : (sort === desc ? '▼' : '▲');
      const params = new URLSearchParams(qsStr);
      params.set('sort', next);
      params.delete('page');
      return `<th class="${hideSm ? 'col-hide-sm' : ''}" style="white-space:nowrap"><a href="/tc-backstage/users?${params.toString()}"`
        + ` style="color:${active ? '#6c63ff' : 'inherit'};text-decoration:none">`
        + `${label} <span style="font-size:10px">${arrow}</span></a></th>`;
    };

    // 한 줄에 일곱 칸이 흐르던 것을 두 줄로 나눈다. 위는 "누구를 찾나"
    // (검색·IP·OS·버전), 아래는 "어떤 조건을 넘나"(최소 레이팅·게임·이탈).
    // 정렬은 표 머리로 옮겼지만, 필터를 다시 걸 때 보던 정렬이 풀리면
    // 곤란하므로 hidden 으로 들고 간다.
    // 폭은 클래스로만 준다(.filter-row 의 f-grow / f-mid / f-num). 인라인
    // 으로 박으면 좁은 화면 규칙이 못 이겨서 폰에서 칸이 삐져나간다.
    const searchForm = `
      <div class="filter-card">
        <div class="filter-title">유저 필터</div>
        <form method="GET" action="/tc-backstage/users" class="filter-form">
          <input type="hidden" name="sort" value="${escapeHtml(sort)}">
          <div class="filter-row">
            <input class="f-grow" type="text" name="q" placeholder="닉네임 또는 계정명 검색..." value="${escapeHtml(search)}">
            <input class="f-mid" type="text" name="ip" placeholder="IP" value="${escapeHtml(ipQuery)}">
            <select class="f-mid" name="platform">
              <option value="">전체 OS</option>
              <option value="ios"${platform === 'ios' ? ' selected' : ''}>iOS</option>
              <option value="android"${platform === 'android' ? ' selected' : ''}>AOS</option>
              <option value="web"${platform === 'web' ? ' selected' : ''}>Web</option>
            </select>
            <select class="f-mid" name="ver">
              <option value="">전체 버전</option>
              ${versionsInUse.map(v => `<option value="${escapeHtml(v.app_version)}"${appVersion === v.app_version ? ' selected' : ''}>${escapeHtml(v.app_version)} (${v.users})</option>`).join('')}
            </select>
          </div>
          <div class="filter-row">
            <span class="f-label">최소</span>
            <input class="f-num" type="number" name="minRating" placeholder="레이팅" value="${escapeHtml(minRating)}">
            <input class="f-num" type="number" name="minGames" placeholder="게임 수" value="${escapeHtml(minGames)}">
            <input class="f-num" type="number" name="minLeaves" placeholder="이탈 수" value="${escapeHtml(minLeaves)}">
            <div class="f-gap"></div>
            <button type="submit" class="btn btn-primary">검색</button>
            ${qsStr ? `<a href="/tc-backstage/users" class="btn btn-secondary">초기화</a>` : ''}
          </div>
        </form>
      </div>
    `;

    let tableContent = '';
    if (data.rows.length > 0) {
      tableContent = `<div class="table-wrap"><table>
        <tr>
          ${sortHeader('닉네임', 'nickname')}<th>권한</th>
          <th class="col-hide-sm">기기</th><th class="col-hide-sm">IP</th>
          ${sortHeader('앱 버전', 'version')}${sortHeader('Lv', 'level')}${sortHeader('골드', 'gold')}<th>토큰</th>
          ${sortHeader('레이팅', 'rating')}${sortHeader('게임', 'games')}${sortHeader('이탈', 'leaves')}
          ${sortHeader('신고', 'reports')}
          ${sortHeader('최근 접속', 'login')}
          ${sortHeader('가입', 'joined', { hideSm: true })}<th></th>
        </tr>
        ${data.rows.map(u => {
          const leaveStyle = (u.leave_count || 0) >= 3 ? 'color:#e53935;font-weight:600' : '';
          const rc = parseInt(u.report_count) || 0;
          const reportStyle = rc >= 5
            ? 'color:#c62828;font-weight:700'
            : rc > 0 ? 'color:#c0563f' : 'color:#bbb';
          return `<tr>
          <td><a href="/tc-backstage/users/${encodeURIComponent(u.nickname)}" style="color:var(--orange-deep);text-decoration:none;font-weight:600">${escapeHtml(u.nickname)}</a></td>
          <td>
            ${u.is_deleted ? '<span class="badge" style="background:#ffebee;color:#c62828">탈퇴</span>' : `<span class="badge" style="background:${u.is_admin ? '#ede7f6' : '#f5f5f5'};color:${u.is_admin ? '#5e35b1' : '#888'}">${u.is_admin ? '관리자' : '일반'}</span>`}
          </td>
          <td class="col-hide-sm">${deviceBadge(u.device_platform)}</td>
          <td class="col-hide-sm" style="font-size:12px;color:#666">${escapeHtml(u.last_ip || '-')}</td>
          <td style="font-size:12px;color:#666">${escapeHtml(u.app_version || '-')}</td>
          <td>${u.level || 1}</td>
          <td style="color:#ff9800;font-weight:600">${(u.gold || 0).toLocaleString()}
            <form method="POST" action="/tc-backstage/users/${encodeURIComponent(u.nickname)}/gold" style="display:inline-flex;gap:2px;margin-left:4px;vertical-align:middle">
              <input type="number" name="amount" placeholder="+/-" style="width:55px;padding:2px 4px;border-radius:4px;border:1px solid #ddd;font-size:11px" required>
              <button type="submit" class="btn btn-primary" style="font-size:10px;padding:2px 6px">Go</button>
            </form>
          </td>
          <td style="color:var(--orange-deep);font-weight:600">${formatNumber(tokenBalances.get(u.nickname) || 0)}
            <form method="POST" action="/tc-backstage/missions/grant" style="display:inline-flex;gap:2px;margin-left:4px;vertical-align:middle">
              <input type="hidden" name="nicknames" value="${escapeHtml(u.nickname)}">
              <input type="hidden" name="send_push" value="1">
              <input type="hidden" name="back" value="${escapeHtml(req.url || '/tc-backstage/users')}">
              <input type="number" name="amount" placeholder="+/-" style="width:55px;padding:2px 4px;border-radius:4px;border:1px solid #ddd;font-size:11px" required>
              <button type="submit" class="btn btn-primary" style="font-size:10px;padding:2px 6px">Go</button>
            </form>
          </td>
          <td style="font-weight:600">${u.rating}</td>
          <!-- Every game type, not just Tichu. Per-game W/L lives on the
               detail page, where the four rows can be read side by side; in
               this list a single Tichu-only ratio was misleading. -->
          <td>${(u.games_all ?? u.total_games ?? 0).toLocaleString()}</td>
          <td style="${leaveStyle}">${u.leave_count || 0}</td>
          <!-- 받은 신고. 한 건이라도 있으면 색을 주되, 1~2건은 흔하므로
               5건 이상만 붉게 — 전부 붉으면 눈에 걸리는 뜻이 사라진다. -->
          <td style="${reportStyle}">${formatNumber(u.report_count || 0)}</td>
          <td style="font-size:12px;color:#888">${u.last_login ? formatDate(u.last_login) : '-'}</td>
          <td class="col-hide-sm" style="font-size:12px;color:#888">${u.created_at ? formatDate(u.created_at) : '-'}</td>
          <td><a href="/tc-backstage/users/${encodeURIComponent(u.nickname)}" class="btn btn-secondary" style="font-size:12px;padding:4px 10px">보기</a></td>
        </tr>`;
        }).join('')}
      </table></div>
      ${pagination(data.page, data.total, data.limit, paginationBase)}`;
    } else {
      tableContent = '<div class="empty">유저 없음</div>';
    }

    // 목록에서 바로 지급·회수한 결과. 안 띄우면 거절된 회수가 성공처럼 보인다.
    const listTokenGrant = url.searchParams.get('tokenGrant');
    const content = `
      ${pageHeader(
        '유저',
        '검색, 정렬, 최소 조건 필터를 유지하면서 현재 페이지의 상태 분포를 바로 읽을 수 있게 정리했습니다.',
        `<span class="btn btn-secondary" style="cursor:default">총 ${formatNumber(data.total)}명</span>`
      )}
      ${listTokenGrant ? `<div class="card" style="border-left:4px solid ${listTokenGrant === 'ok' ? '#2e7d32' : '#c62828'};
          color:${listTokenGrant === 'ok' ? '#2e7d32' : '#c62828'};font-weight:700;white-space:pre-wrap">${
        escapeHtml(url.searchParams.get('msg') || (listTokenGrant === 'ok' ? '처리했습니다.' : '처리하지 못했습니다.'))
      }</div>` : ''}
      ${summaryStrip([
        { label: '현재 페이지', value: formatNumber(data.rows.length), meta: search ? `검색어: ${escapeHtml(search)}` : '필터 결과' },
        { label: '관리자', value: formatNumber(adminCount), valueColor: '#5e35b1' },
        { label: '탈퇴 계정', value: formatNumber(deletedCount), valueColor: '#c0563f' },
        { label: '주의 유저', value: formatNumber(highRiskUsers), meta: `평균 레이팅 ${formatNumber(avgRating)}` }
      ])}
      <div class="card">
        ${searchForm}
        ${tableContent}
      </div>
    `;
    return html(res, layout('유저', content, 'users'));
  }

  // User detail
  const userDetailMatch = pathname.match(/^\/tc-backstage\/users\/([^/]+)$/);
  if (userDetailMatch && method === 'GET') {
    const nickname = decodeURIComponent(userDetailMatch[1]);
    const [
      user, recentMatchPage, goldHistory, purchaseHistory, attendance,
      inventory, dmPartners, reportSummary, reportsReceived,
    ] =
      await Promise.all([
        getUserDetail(nickname),
        // Five of each. The full lists live on their own pages — a heavy
        // account put hundreds of rows on this page and buried everything
        // under them.
        //
        // The paged shape, not the bare one: without opts every game type is
        // capped at `limit` and merged with no global slice (so the profile
        // popup's per-tab lists cannot starve each other), which here meant
        // five games' worth of five — twenty-five rows under a "최근 5건"
        // heading.
        getRecentMatches(nickname, 5, { offset: 0 }),
        getAdminGoldHistory(nickname, 5),
        getAdminPurchaseHistory(nickname, 5),
        getAttendanceForNickname(nickname),
        getAdminUserInventory(nickname),
        getAdminDmPartners(nickname),
        getUserReportSummary(nickname),
        // 20건까지. 더 많으면 '신고' 페이지의 방별 묶음에서 본다.
        getUserReportsReceived(nickname, 20),
      ]);
    if (!user) return html(res, layout('찾을 수 없음', '<div class="empty">유저를 찾을 수 없습니다</div>', 'users'), 404);

    // Set-title bounces back here with a reason key when it refuses.
    const TITLE_ERRORS = {
      custom_title_empty: '칭호를 입력해 주세요.',
      custom_title_charset: '보이지 않거나 글자 밖으로 삐져나오는 문자는 쓸 수 없습니다.',
      custom_title_too_long: `칭호는 ${TITLE_ADMIN_MAX}자까지 저장됩니다.`,
      custom_title_color: '색상을 다시 선택해 주세요.',
      db_user_not_found: '유저를 찾을 수 없습니다.',
      db_update_failed: '저장에 실패했습니다.',
    };
    const errKey = url.searchParams.get('err');
    const errorBanner = errKey
      ? `<div class="card" style="border-left:4px solid #e53935;color:#c62828">${escapeHtml(TITLE_ERRORS[errKey] || errKey)}</div>`
      : '';

    const recentMatches = recentMatchPage?.matches || [];

    // Result of an extend, bounced back through the query string.
    const extended = url.searchParams.get('extended');
    const extendNotice = extended === 'ok'
      ? `<div style="margin-top:8px;color:#2e7d32;font-weight:700">${escapeHtml(url.searchParams.get('msg') || '연장했습니다.')}</div>`
      : extended === 'fail'
      ? `<div style="margin-top:8px;color:#c62828;font-weight:700">${escapeHtml(url.searchParams.get('msg') || '연장하지 못했습니다.')}</div>`
      : '';

    // 토큰 지급·회수 결과. 이걸 띄우지 않으면 거절된 회수가 성공처럼 보인다
    // — 잔액이 그대로인 것은 "안 바뀐 것"과 "실패한 것"이 같은 모양이다.
    const tokenGrant = url.searchParams.get('tokenGrant');
    const tokenGrantNotice = tokenGrant
      ? `<div class="card" style="border-left:4px solid ${tokenGrant === 'ok' ? '#2e7d32' : '#c62828'};
             color:${tokenGrant === 'ok' ? '#2e7d32' : '#c62828'};font-weight:700;white-space:pre-wrap">${
          escapeHtml(url.searchParams.get('msg') || (tokenGrant === 'ok' ? '처리했습니다.' : '처리하지 못했습니다.'))
        }</div>`
      : '';

    const winRate = user.total_games > 0 ? Math.round((user.wins / user.total_games) * 100) : 0;
    const purchaseSummary = purchaseHistory?.summary || {
      totalSpent: 0,
      totalPurchases: 0,
      permanentCount: 0,
      temporaryCount: 0,
      activeCount: 0,
    };

    // Chat ban status
    let chatBanHtml = '<span style="color:#4caf50;font-weight:600">없음</span>';
    if (user.chat_ban_until) {
      const remaining = new Date(user.chat_ban_until) - new Date();
      if (remaining > 0) {
        const mins = Math.ceil(remaining / 60000);
        const hours = Math.floor(mins / 60);
        const display = hours > 0 ? `${hours}시간 ${mins % 60}분` : `${mins}분`;
        chatBanHtml = `<span style="color:#e53935;font-weight:600">${display} 남음</span> <span style="color:#888;font-size:12px">(${formatDate(user.chat_ban_until)}까지)</span>`;
      }
    }

    const content = `
      ${pageHeader('유저 상세', '플레이 기록, 골드 흐름, 실제 구매 아이템까지 한 페이지에서 확인할 수 있게 구성했습니다.')}
      ${tokenGrantNotice}
      ${errorBanner}
      ${summaryStrip([
        { label: '현재 골드', value: formatNumber(user.gold || 0), valueColor: '#d07a16', meta: `레벨 ${formatNumber(user.level || 1)}` },
        { label: '누적 구매', value: formatNumber(purchaseSummary.totalPurchases), meta: `총 ${formatNumber(purchaseSummary.totalSpent)} 골드 사용` },
        { label: '영구 / 기간제', value: `${formatNumber(purchaseSummary.permanentCount)} / ${formatNumber(purchaseSummary.temporaryCount)}`, meta: `활성 ${formatNumber(purchaseSummary.activeCount)}개` },
        { label: '전적', value: `${formatNumber(user.wins)}승`, meta: `${formatNumber(user.losses)}패 · 승률 ${formatPercent(winRate)}` }
      ])}
      <div class="card" style="margin-bottom:14px">
        <div class="section-label" style="margin-bottom:8px">출석 보상</div>
        <div class="detail-grid" style="grid-template-columns:130px 1fr">
          <div class="label">오늘 출석</div>
          <div class="value">${attendance.claimedToday
            ? '<span class="badge" style="background:#e8f5e9;color:#2e7d32">완료</span>'
            : '<span class="badge" style="background:#fff3e0;color:#e65100">미출석</span>'}</div>
          <div class="label">현재 streak</div>
          <div class="value" style="font-weight:600">${formatNumber(attendance.currentStreak || 0)}일차${attendance.currentStreak === 7 ? ' 🎉' : ''}</div>
          <div class="label">누적 출석</div>
          <div class="value">${formatNumber(attendance.totalClaims || 0)}회</div>
          <div class="label">마지막 출석일</div>
          <div class="value">${attendance.lastClaimDate ? new Date(attendance.lastClaimDate).toLocaleDateString('ko-KR', { timeZone: 'Asia/Seoul' }) : '<span style="color:#888">없음</span>'}</div>
        </div>
      </div>
      <div class="card">
        <div class="detail-grid" style="grid-template-columns:130px 1fr">
          <div class="label">닉네임</div><div class="value" style="font-weight:600">${escapeHtml(user.nickname)}${user.is_deleted ? ' <span class="badge" style="background:#ffebee;color:#c62828">탈퇴</span>' : ''}</div>
          ${user.is_deleted ? `<div class="label">탈퇴일</div><div class="value" style="color:#c62828">${formatDate(user.deleted_at)}</div>` : ''}
          <div class="label">앱 관리자</div><div class="value">
            <span class="badge" style="background:${user.is_admin ? '#ede7f6' : '#f5f5f5'};color:${user.is_admin ? '#5e35b1' : '#888'}">${user.is_admin ? '관리자' : '일반'}</span>
            <form method="POST" action="/tc-backstage/users/${encodeURIComponent(user.nickname)}/admin" style="display:inline-flex;align-items:center;gap:6px;margin-left:12px"
              onsubmit="return confirm('${jsEscape(user.nickname)} 유저를 ${user.is_admin ? '관리자에서 해제' : '관리자로 지정'}하시겠습니까?')">
              <input type="hidden" name="is_admin" value="${user.is_admin ? '0' : '1'}">
              <button type="submit" class="btn btn-secondary" style="font-size:11px;padding:4px 10px">${user.is_admin ? '권한 해제' : '관리자 지정'}</button>
            </form>
          </div>
          <div class="label">계정명</div><div class="value">${escapeHtml(user.username)}
            ${user.is_deleted ? '' : `<form method="POST" action="/tc-backstage/users/${encodeURIComponent(user.nickname)}/reset-password" style="display:inline-flex;margin-left:12px"
              onsubmit="return confirm('${jsEscape(user.nickname)} 유저의 비밀번호를 임시 비밀번호로 바꿉니다. 기존 비밀번호는 더 이상 쓸 수 없습니다.')">
              <button type="submit" class="btn btn-secondary" style="font-size:11px;padding:4px 10px">임시 비밀번호 발급</button>
            </form>`}
          </div>
          <div class="label">레벨 / 경험치</div><div class="value">Lv.${user.level || 1} <span style="color:#888;font-size:12px;font-weight:400">(${(user.exp_total || 0).toLocaleString()} XP)</span>
            <form method="POST" action="/tc-backstage/users/${encodeURIComponent(user.nickname)}/exp" style="display:inline-flex;align-items:center;gap:4px;margin-left:12px">
              <input type="number" name="amount" placeholder="±XP" style="width:80px;padding:4px 8px;border-radius:6px;border:1px solid #ddd;font-size:12px" required>
              <button type="submit" class="btn btn-primary" style="font-size:11px;padding:4px 10px">지급</button>
            </form>
          </div>
          <div class="label">골드</div><div class="value" style="color:#ff9800;font-weight:600">${(user.gold || 0).toLocaleString()}
            <form method="POST" action="/tc-backstage/users/${encodeURIComponent(user.nickname)}/gold" style="display:inline-flex;align-items:center;gap:4px;margin-left:12px">
              <input type="number" name="amount" placeholder="+/-" style="width:80px;padding:4px 8px;border-radius:6px;border:1px solid #ddd;font-size:12px" required>
              <button type="submit" class="btn btn-primary" style="font-size:11px;padding:4px 10px">지급</button>
            </form>
          </div>
          <div class="label">미션 토큰</div><div class="value" style="color:var(--orange-deep);font-weight:600">${formatNumber(await missions.getBalance(user.nickname))}
            <form method="POST" action="/tc-backstage/missions/grant" style="display:inline-flex;align-items:center;gap:4px;margin-left:12px">
              <input type="hidden" name="nicknames" value="${escapeHtml(user.nickname)}">
              <input type="hidden" name="send_push" value="1">
              <input type="hidden" name="back" value="/tc-backstage/users/${encodeURIComponent(user.nickname)}">
              <input type="number" name="amount" placeholder="+/-" style="width:80px;padding:4px 8px;border-radius:6px;border:1px solid #ddd;font-size:12px" required>
              <input type="text" name="memo" placeholder="사유(선택)" maxlength="50" style="width:120px;padding:4px 8px;border-radius:6px;border:1px solid #ddd;font-size:12px">
              <button type="submit" class="btn btn-primary" style="font-size:11px;padding:4px 10px">지급</button>
            </form>
            <a href="/tc-backstage/missions/ledger?nickname=${encodeURIComponent(user.nickname)}" style="font-size:12px;margin-left:10px">장부</a>
          </div>
          <div class="label">레이팅</div><div class="value" style="font-weight:600">${user.rating}</div>
          <div class="label">시즌 레이팅</div><div class="value">${user.season_rating || 1000}</div>
          <div class="label">티츄 전적</div><div class="value">${user.total_games}판 · ${user.wins}승 / ${user.losses}패 (${winRate}%)</div>
          <div class="label">SK 전적</div><div class="value">${user.sk_total_games || 0}판 · ${user.sk_wins || 0}승 / ${user.sk_losses || 0}패 (${user.sk_total_games > 0 ? Math.round((user.sk_wins || 0) / user.sk_total_games * 100) : 0}%)</div>
	          <div class="label">LL 전적</div><div class="value">${user.ll_total_games || 0}판 · ${user.ll_wins || 0}승 / ${user.ll_losses || 0}패 (${user.ll_total_games > 0 ? Math.round((user.ll_wins || 0) / user.ll_total_games * 100) : 0}%)</div>
	          <div class="label">마이티 레이팅</div><div class="value" style="font-weight:600">${user.mighty_rating || 1000}</div>
	          <div class="label">마이티 전적</div><div class="value">${user.mighty_total_games || 0}판 · ${user.mighty_wins || 0}승 / ${user.mighty_losses || 0}패 (${user.mighty_total_games > 0 ? Math.round((user.mighty_wins || 0) / user.mighty_total_games * 100) : 0}%)</div>
	          <div class="label">이탈 수</div><div class="value" style="color:${(user.leave_count || 0) >= 3 ? '#e53935' : '#333'}">${user.leave_count || 0}</div>
          <div class="label">받은 신고</div><div class="value">
            <span style="font-weight:700;color:${reportSummary.received >= 5 ? '#c62828' : reportSummary.received > 0 ? '#c0563f' : '#333'}">${formatNumber(reportSummary.received)}</span>
            ${reportSummary.received > 0 ? `<span style="color:#888;font-size:12px"> · ${formatNumber(reportSummary.reporters)}명이 신고${reportSummary.status.pending ? ` · 미처리 ${formatNumber(reportSummary.status.pending)}` : ''}</span>
            <a href="#reports-received" style="font-size:12px;margin-left:6px">내역</a>` : ''}
          </div>
          <div class="label" title="이 사람이 다른 사람을 신고한 횟수입니다. 받은 신고만 보면 시비에 휘말린 사람과 상습 신고자를 구분할 수 없습니다.">한 신고 ⓘ</div><div class="value">${formatNumber(reportSummary.made)}</div>
          <div class="label">문의</div><div class="value">${user.inquiry_count}</div>
          <div class="label">광고 보상</div><div class="value"><span style="color:#43a047;font-weight:600">${user.ad_reward_today || 0}/5 오늘</span> <span style="color:#888;font-size:12px">(총 ${user.ad_reward_total || 0}회 / ${((user.ad_reward_total || 0) * 50).toLocaleString()}골드)</span></div>
          <div class="label">가입일</div><div class="value">${formatDate(user.created_at)}</div>
          <div class="label">최근 접속</div><div class="value">${formatDate(user.last_login)}</div>
          <div class="label">채팅 금지</div><div class="value">${chatBanHtml}</div>
        </div>
      </div>

      <div class="card">
        <h3>기기 정보</h3>
        <div class="detail-grid" style="grid-template-columns:130px 1fr">
          <div class="label">플랫폼</div><div class="value">${deviceBadge(user.device_platform)}</div>
          <div class="label">기기 모델</div><div class="value">${escapeHtml(user.device_model || '-')}</div>
          <div class="label">OS 버전</div><div class="value">${escapeHtml(user.os_version || '-')}</div>
          <div class="label">앱 버전</div><div class="value">${escapeHtml(user.app_version || '-')}</div>
          <div class="label">최근 IP</div><div class="value">${escapeHtml(user.last_ip || '-')}</div>
          <div class="label">FCM 토큰</div><div class="value" style="word-break:break-all;font-size:12px">${escapeHtml(user.fcm_token || '-')}</div>
        </div>
      </div>

      <div class="card">
        <h3>골드 히스토리
          <span style="font-size:13px;color:#888;font-weight:400">최근 ${goldHistory?.history?.length || 0}건</span>
          <a href="/tc-backstage/users/${encodeURIComponent(user.nickname)}/gold-history"
             style="font-size:13px;font-weight:600;margin-left:8px">전체 보기 →</a>
        </h3>
        ${goldHistory?.success && goldHistory.history.length > 0
          ? renderGoldHistoryTable(goldHistory.history)
          : `<div class="empty">${escapeHtml(goldHistory?.message || '표시할 골드 내역이 없습니다')}</div>`}
      </div>

      <div class="card">
        <h3>보유 아이템 <span style="font-size:13px;color:#888;font-weight:400">(${inventory?.items?.length || 0})</span></h3>
        <div style="font-size:12.5px;color:var(--muted);line-height:1.6;margin-bottom:12px">
          이 유저가 지금 들고 있는 것 전부입니다 — 상점에서 산 것, 쿠폰으로 받은 것, 시즌 보상까지.
          <b>일수에 음수를 넣으면 줄어듭니다.</b>
          이미 만료된 것을 연장하면 만료일이 아니라 <b>지금</b>부터 계산합니다 (상점에서 재구매할 때와 같은 규칙).
          ${extendNotice}
        </div>
        ${inventory?.items?.length ? `
          <div class="table-wrap"><table>
            <tr><th>아이템</th><th>분류</th><th>출처</th><th>획득</th><th>만료</th><th>상태</th><th>연장</th><th>회수</th></tr>
            ${inventory.items.map(it => {
              const expires = it.expires_at ? new Date(it.expires_at) : null;
              const live = it.is_permanent || !expires || expires.getTime() > Date.now();
              const leftDays = expires
                ? Math.ceil((expires.getTime() - Date.now()) / 86400000)
                : null;
              const state = it.is_permanent
                ? '<span class="badge" style="background:#ede7f6;color:#4527a0">영구</span>'
                : live
                ? `<span class="badge" style="background:#e8f5e9;color:#2e7d32">${leftDays === null ? '무기한' : `${leftDays}일 남음`}</span>`
                : '<span class="badge" style="background:#ffebee;color:#c62828">만료</span>';
              const sourceLabels = {
                shop: '상점', coupon: '쿠폰', admin: '어드민',
                season: '시즌', reward: '보상', tc_users: '별도 보관',
              };
              // A permanent item and one with no expiry have nothing to move.
              const canExtend = !it.is_permanent && it.expires_at;
              return `<tr${live ? '' : ' style="opacity:.62"'}>
                <td>
                  <div style="font-weight:700">${escapeHtml(it.name_ko || it.item_key)}${it.equipped ? ' <span class="badge" style="background:#e1f5fe;color:#0277bd">착용 중</span>' : ''}</div>
                  <div class="muted mono" style="font-size:11px">${escapeHtml(it.item_key)}</div>
                </td>
                <td>${escapeHtml(it.category || '-')}${it.is_season ? ' <span class="badge" style="background:#e8f5e9;color:#2e7d32">시즌</span>' : ''}</td>
                <td style="font-size:12px">${escapeHtml(sourceLabels[it.source] || it.source || '-')}</td>
                <td style="font-size:12px;color:#888">${it.acquired_at ? formatDate(it.acquired_at) : '-'}</td>
                <td style="font-size:12px;color:#888">${expires ? formatDate(expires) : '-'}</td>
                <td>${state}</td>
                <td>${canExtend ? `
                  <form method="POST" action="/tc-backstage/users/${encodeURIComponent(user.nickname)}/items/extend" style="display:flex;gap:6px;align-items:center">
                    <input type="hidden" name="item_key" value="${escapeHtml(it.item_key)}">
                    <input type="number" name="days" value="7" step="1"
                           style="width:70px;padding:5px 7px;border:1px solid var(--line);border-radius:7px">
                    <button class="btn" style="padding:5px 11px">적용</button>
                  </form>` : '<span class="muted" style="font-size:12px">-</span>'}</td>
                <td>
                  <form method="POST" action="/tc-backstage/users/${encodeURIComponent(user.nickname)}/items/revoke"
                        style="display:flex;gap:6px;align-items:center"
                        onsubmit="return confirm('${escapeHtml((it.name_ko || it.item_key).replace(/'/g, ''))} 을(를) 회수합니다. 착용 중이면 해제됩니다. 되돌릴 수 없습니다.')">
                    <input type="hidden" name="item_key" value="${escapeHtml(it.item_key)}">
                    <label style="font-size:11.5px;color:var(--muted);display:flex;align-items:center;gap:3px;white-space:nowrap">
                      <input type="checkbox" name="refund_gold" value="1"${it.price ? '' : ' disabled'}>
                      ${it.price
                        ? `${formatNumber(it.price)}G 환불${it.source && it.source !== 'shop'
                            ? ' <span style="color:#c62828">(무상 지급)</span>' : ''}`
                        : '환불 없음'}
                    </label>
                    <button class="btn btn-danger" style="padding:5px 11px">회수</button>
                  </form>
                </td>
              </tr>`;
            }).join('')}
          </table></div>
        ` : `<div class="empty">보유 중인 아이템이 없습니다</div>`}
      </div>

      <div class="card" id="reports-received">
        <h3>받은 신고
          <span style="font-size:13px;color:#888;font-weight:400">${formatNumber(reportSummary.received)}건${reportSummary.received > reportsReceived.length ? ` 중 최근 ${reportsReceived.length}건` : ''}</span>
        </h3>
        ${reportSummary.reasons.length ? `
          <div style="font-size:12.5px;color:var(--muted);line-height:1.9;margin-bottom:12px">
            사유별 —
            ${reportSummary.reasons.map((r) => `<span style="display:inline-block;background:#f4f1ea;border-radius:10px;padding:2px 9px;margin-right:4px">${escapeHtml(r.reason)} <b>${formatNumber(r.n)}</b></span>`).join('')}
          </div>
        ` : ''}
        ${reportsReceived.length ? `
          <div class="table-wrap"><table>
            <tr><th>날짜</th><th>신고자</th><th>사유</th><th>방</th><th>상태</th><th></th></tr>
            ${reportsReceived.map((r) => `<tr>
              <td style="white-space:nowrap;font-size:12px;color:#888">${formatDate(r.created_at)}</td>
              <td><a href="/tc-backstage/users/${encodeURIComponent(r.reporter_nickname)}">${escapeHtml(r.reporter_nickname)}</a></td>
              <td class="cell-ellipsis" style="max-width:260px">${escapeHtml(r.reason || '') || '-'}</td>
              <td style="font-size:12px;color:#888">${escapeHtml(r.room_id || '') || '-'}</td>
              <td>${statusBadge(r.status)}</td>
              <td><a class="btn btn-secondary" style="font-size:12px;padding:5px 12px"
                     href="/tc-backstage/reports/group?target=${encodeURIComponent(user.nickname)}&room=${encodeURIComponent(r.room_id || '')}">그 방 보기</a></td>
            </tr>`).join('')}
          </table></div>
        ` : '<div class="empty">받은 신고가 없습니다</div>'}
      </div>

      <div class="card">
        <h3>친구 대화 <span style="font-size:13px;color:#888;font-weight:400">${dmPartners.length}명과</span></h3>
        <div style="font-size:12.5px;color:var(--muted);line-height:1.6;margin-bottom:12px">
          신고가 들어왔을 때 무슨 말이 오갔는지 확인하는 용도입니다.
          <b>사적인 대화이므로 내용은 여기 펼치지 않습니다</b> — 필요한 상대만 눌러서 보세요.
        </div>
        ${dmPartners.length ? `
          <div class="table-wrap"><table>
            <tr><th>상대</th><th style="text-align:right">주고받은 수</th><th style="text-align:right">이 유저가 보낸 수</th><th>마지막</th><th></th></tr>
            ${dmPartners.map((p) => `<tr>
              <td><a href="/tc-backstage/users/${encodeURIComponent(p.partner)}" style="font-weight:700">${escapeHtml(p.partner)}</a></td>
              <td style="text-align:right;font-weight:700">${formatNumber(p.messages)}</td>
              <td style="text-align:right">${formatNumber(p.sent)}</td>
              <td style="font-size:12px;color:#888">${formatDate(p.last_at)}</td>
              <td><a class="btn btn-secondary" style="font-size:12px;padding:5px 12px"
                     href="/tc-backstage/users/${encodeURIComponent(user.nickname)}/dm/${encodeURIComponent(p.partner)}">대화 보기</a></td>
            </tr>`).join('')}
          </table></div>
        ` : '<div class="empty">주고받은 대화가 없습니다</div>'}
      </div>

      <div class="card">
        <h3>상점 구매 내역
          <span style="font-size:13px;color:#888;font-weight:400">최근 ${purchaseHistory?.purchases?.length || 0}건</span>
          <a href="/tc-backstage/users/${encodeURIComponent(user.nickname)}/purchases"
             style="font-size:13px;font-weight:600;margin-left:8px">전체 보기 →</a>
        </h3>
        ${purchaseHistory?.success && purchaseHistory.purchases.length > 0
          ? renderPurchaseTable(purchaseHistory.purchases)
          : `<div class="empty">${escapeHtml(purchaseHistory?.message || '상점 구매 내역이 없습니다')}</div>`}
      </div>

      ${user.fcm_token ? `<div class="card">
        <h3>푸시 알림</h3>
        ${url.searchParams.get('push') === 'ok' ? '<div style="color:#4caf50;margin-bottom:12px;font-weight:600">푸시 전송 완료</div>' : ''}
        ${url.searchParams.get('push') === 'fail' ? `<div style="color:#e53935;margin-bottom:12px;font-weight:600">푸시 전송 실패: ${escapeHtml(url.searchParams.get('reason') || 'unknown')}</div>` : ''}
        <form method="POST" action="/tc-backstage/users/${encodeURIComponent(user.nickname)}/push">
          <input type="text" name="title" placeholder="제목" required style="margin-bottom:8px">
          <textarea name="body" rows="3" placeholder="내용" required></textarea>
          <div style="margin-top:8px"><button type="submit" class="btn btn-primary">푸시 전송</button></div>
        </form>
      </div>` : ''}

      ${(() => {
        const active = user.profile_photo_status === 'active'
          && user.profile_photo_key
          && (!user.profile_photo_expires_at || new Date(user.profile_photo_expires_at) > new Date());
        const photoUrl = active ? minioClient.publicUrl(user.profile_photo_key) : null;
        return `<div class="card">
        <h3>프로필 사진</h3>
        ${active
          ? `<div style="display:flex;align-items:center;gap:16px;flex-wrap:wrap">
              <img src="${escapeHtml(photoUrl)}" alt="프로필 사진" style="width:96px;height:96px;border-radius:12px;object-fit:cover;border:1px solid #eee">
              <div style="font-size:13px;color:#666">
                <div>상태: <span class="badge" style="background:#e8f5e9;color:#2e7d32">활성</span></div>
                <div style="margin-top:4px">만료: ${user.profile_photo_expires_at ? formatDate(user.profile_photo_expires_at) : '무기한'}</div>
              </div>
              <form method="POST" action="/tc-backstage/users/${encodeURIComponent(user.nickname)}/clear-photo" style="margin-left:auto"
                onsubmit="return confirm('${jsEscape(user.nickname)} 유저의 프로필 사진을 강제 삭제하시겠습니까? (남은 이용권은 유지되어 재업로드 가능)')">
                <button type="submit" class="btn btn-secondary" style="color:#c62828;border-color:#f0c0c0">사진 강제 삭제</button>
              </form>
            </div>`
          : '<span style="color:#888;font-weight:600">설정된 프로필 사진 없음</span>'}
      </div>`;
      })()}

      ${(() => {
        const text = user.custom_title_text;
        const worn = (user.title_key || '').startsWith('custom:');
        // Always rendered, even with no title: this is also where an operator
        // title is written, and there is nothing to click if the card only
        // appears once one exists.
        const color = (user.title_key || '').startsWith('custom:')
          ? user.title_key.slice('custom:'.length)
          : (user.custom_title_color || 'rose');
        const colorOptions = Object.keys(CUSTOM_TITLE_HEX).map((c) =>
          `<option value="${c}" ${c === color ? 'selected' : ''}>${c}</option>`
        ).join('');
        return `<div class="card">
        <h3>커스텀 칭호</h3>
        <div style="display:flex;align-items:center;gap:16px;flex-wrap:wrap">
          <div style="font-size:20px;font-weight:800;color:${escapeHtml(CUSTOM_TITLE_HEX[color] || '#5A4038')}">
            ${escapeHtml(text || '(없음)')}
          </div>
          <div style="font-size:13px;color:#666">
            <div>상태: ${worn
              ? '<span class="badge" style="background:#e8f5e9;color:#2e7d32">착용 중</span>'
              : '<span class="badge" style="background:#eee;color:#666">미착용</span>'}</div>
            <div style="margin-top:4px">색상: ${escapeHtml(color || '-')}</div>
          </div>
          ${text || worn ? `<form method="POST" action="/tc-backstage/users/${encodeURIComponent(user.nickname)}/clear-title" style="margin-left:auto"
            onsubmit="return confirm('${jsEscape(user.nickname)} 유저의 커스텀 칭호를 삭제하시겠습니까? (남은 이용권은 유지되어 다시 작성 가능)')">
            <button type="submit" class="btn btn-secondary" style="color:#c62828;border-color:#f0c0c0">칭호 삭제</button>
          </form>` : ''}
        </div>
        <form method="POST" action="/tc-backstage/users/${encodeURIComponent(user.nickname)}/set-title"
          style="display:flex;align-items:center;gap:8px;flex-wrap:wrap;margin-top:14px;padding-top:14px;border-top:1px solid #eee">
          <input type="text" name="title" value="${escapeHtml(text)}" maxlength="${TITLE_ADMIN_MAX}"
            placeholder="운영자 칭호 (${TITLE_ADMIN_MAX}자까지)" required
            style="flex:1;min-width:220px;padding:8px 12px;border-radius:8px;border:1px solid #ddd;font-size:14px">
          <select name="color" style="padding:8px 12px;border-radius:8px;border:1px solid #ddd;font-size:14px">${colorOptions}</select>
          <button type="submit" class="btn">칭호 지정</button>
          <div style="flex-basis:100%;font-size:12px;color:#888">
            운영자가 쓰는 칭호에는 글자 수 제한·허용문자·금지어가 적용되지 않습니다.
            이용권이 없으면 무기한 이용권을 함께 지급하며, 이미 있으면 기간은 건드리지 않습니다.
          </div>
        </form>
      </div>`;
      })()}

      <div class="card">
        <h3>채팅 금지</h3>
        <form method="POST" action="/tc-backstage/users/${encodeURIComponent(user.nickname)}/chat-ban" style="display:flex;align-items:center;gap:8px;flex-wrap:wrap">
          <select name="duration" style="padding:8px 12px;border-radius:8px;border:1px solid #ddd;font-size:14px">
            <option value="0">해제</option>
            <option value="30">30분</option>
            <option value="60">1시간</option>
            <option value="180">3시간</option>
            <option value="360">6시간</option>
            <option value="720">12시간</option>
            <option value="1440">1일</option>
            <option value="4320">3일</option>
            <option value="10080">7일</option>
            <option value="43200">30일</option>
          </select>
          <button type="submit" class="btn btn-primary">적용</button>
        </form>
      </div>

      <div class="card">
        <h3>관리자 메모</h3>
        <form method="POST" action="/tc-backstage/users/${encodeURIComponent(user.nickname)}/memo">
          <textarea name="memo" rows="3" placeholder="관리자 메모 (신고 이력, 주의사항 등)">${escapeHtml(user.admin_memo || '')}</textarea>
          <div style="margin-top:8px"><button type="submit" class="btn btn-primary">메모 저장</button></div>
        </form>
      </div>

      <div class="card">
        <h3>최근 매치
          <span style="font-size:13px;color:#888;font-weight:400">최근 ${recentMatches.length}건</span>
          <a href="/tc-backstage/users/${encodeURIComponent(user.nickname)}/matches"
             style="font-size:13px;font-weight:600;margin-left:8px">전체 보기 →</a>
        </h3>
        ${recentMatches.length > 0
          ? renderUserMatchTable(recentMatches)
          : '<div class="empty">매치 기록 없음</div>'}
      </div>

      <div class="card" style="margin-top:0">
        <h3 style="color:#e53935">위험 영역</h3>
        <form method="POST" action="/tc-backstage/users/${encodeURIComponent(user.nickname)}/ban"
              onsubmit="return confirm('정말 이 유저를 차단(삭제)하시겠습니까? 되돌릴 수 없습니다.')">
          <button type="submit" class="btn btn-danger">유저 차단 (계정 삭제)</button>
        </form>
      </div>
      <a href="/tc-backstage/users" class="btn btn-secondary">목록으로</a>
    `;
    return html(res, layout(`유저: ${escapeHtml(user.nickname)}`, content, 'users'));
  }

  // Chat ban
  const chatBanMatch = pathname.match(/^\/tc-backstage\/users\/([^/]+)\/chat-ban$/);
  if (chatBanMatch && method === 'POST') {
    const nickname = decodeURIComponent(chatBanMatch[1]);
    const body = await parseBody(req);
    const duration = parseInt(body.duration) || 0;
    await setChatBan(nickname, duration);
    return redirect(res, `/tc-backstage/users/${encodeURIComponent(nickname)}`);
  }

  // Password recovery requests, each held against the account it names.
  const recoveryDoneMatch = pathname.match(/^\/tc-backstage\/recovery\/(\d+)\/done$/);
  if (recoveryDoneMatch && method === 'POST') {
    await resolveRecoveryRequest(parseInt(recoveryDoneMatch[1], 10));
    return redirect(res, '/tc-backstage/recovery');
  }
  if (pathname === '/tc-backstage/app-images' && method === 'GET') {
    const rows = await getAppAssetManifestRows();
    const notice = {
      saved: '저장했습니다. 배경은 앱을 켜면, 스플래시는 그다음 실행부터 바뀝니다.',
      reset: '기본 이미지로 되돌렸습니다.',
      file_too_large: '파일이 5MB를 넘습니다.',
      no_file: '파일을 선택해 주세요.',
      bad_image: '이미지를 읽지 못했습니다. JPG, PNG, WebP 파일을 올려 주세요.',
    }[url.searchParams.get('m')];
    const card = (kind, title, help) => {
      const row = rows.find((r) => r.kind === kind);
      return `<div class="card">
        <h3 style="margin-top:0">${title}</h3>
        <p style="font-size:13px;color:#888">${help}</p>
        ${row
          ? `<img src="/app-assets/${kind}/${escapeHtml(row.hash)}" alt="" style="max-width:220px;max-height:420px;border-radius:12px;display:block">
             <p style="font-size:13px;color:#888">${row.width}×${row.height} · ${Math.round(row.bytes / 1024)}KB · ${formatDate(row.updated_at)}</p>`
          : '<p><strong>앱에 들어 있는 기본 이미지</strong>를 쓰는 중입니다.</p>'}
        <form method="POST" action="/tc-backstage/app-images/${kind}" enctype="multipart/form-data" style="display:flex;gap:8px;flex-wrap:wrap;align-items:center">
          <input type="file" name="image" accept="image/png,image/jpeg,image/webp" required>
          <button type="submit" class="btn btn-primary">올리기</button>
        </form>
        ${row ? `<form method="POST" action="/tc-backstage/app-images/${kind}/reset" style="margin-top:8px"
            onsubmit="return confirm('앱에 들어 있는 기본 이미지로 되돌립니다.')">
            <button type="submit" class="btn btn-secondary">기본 이미지로 되돌리기</button></form>` : ''}
      </div>`;
    };
    const content = `
      ${notice ? `<div class="card"><p style="margin:0">${notice}</p></div>` : ''}
      <p style="font-size:13px;color:#888">모든 사용자에게 적용됩니다. 테마를 장착한 사용자는 아래쪽 패널에 테마 색이 그대로 나옵니다. 권장 세로 1290×2796, 주인공은 위에서 15~35% 높이.</p>
      ${card('background', '배경 이미지', '로비 위쪽에 보입니다.')}
      ${card('splash', '스플래시 이미지', '앱을 켤 때 처음 보이는 그림입니다.')}`;
    return html(res, layout('앱 이미지', content, 'appimages'));
  }

  const appImageMatch = pathname.match(/^\/tc-backstage\/app-images\/(background|splash)(\/reset)?$/);
  if (appImageMatch && method === 'POST') {
    const [, kind, reset] = appImageMatch;
    let result = 'reset';
    if (reset) {
      await deleteAppAsset(kind);
    } else {
      try {
        await saveAppImage(kind, await readImageUpload(req));
        result = 'saved';
      } catch (e) {
        console.warn('[app-assets] upload failed:', e.message);
        result = ['file_too_large', 'no_file'].includes(e.message) ? e.message : 'bad_image';
      }
    }
    return redirect(res, `/tc-backstage/app-images?m=${result}`);
  }

  if (pathname === '/tc-backstage/recovery' && method === 'GET') {
    const rows = await getRecoveryRequests();
    const badge = (bg, color, label) => `<span class="badge" style="background:${bg};color:${color}">${label}</span>`;
    // Token and IP are compared here and never printed for the token.
    const compare = (mine, theirs) => (!mine || !theirs
      ? badge('#f5f5f5', '#888', '비교 불가')
      : mine === theirs ? badge('#e8f5e9', '#2e7d32', '일치') : badge('#fff3e0', '#e65100', '불일치'));
    const device = (platform, model, os) => escapeHtml([platform, model, os].filter(Boolean).join(' · ') || '-');
    const card = (r) => {
      const pending = r.status === 'pending';
      const found = !!r.account_nickname;
      const userUrl = found ? `/tc-backstage/users/${encodeURIComponent(r.account_nickname)}` : '';
      const compareRows = found ? `
          <tr><td>닉네임</td><td>${escapeHtml(r.nickname)}</td><td>${escapeHtml(r.account_nickname)}</td><td>${compare(r.nickname, r.account_nickname)}</td></tr>
          <tr><td>푸시 토큰</td><td>${r.fcm_token ? '있음' : '없음'}</td><td>${r.account_fcm_token ? '있음' : '없음'}</td><td>${compare(r.fcm_token, r.account_fcm_token)}</td></tr>
          <tr><td>기기</td><td>${device(r.device_platform, r.device_model, r.os_version)}</td><td>${device(r.account_platform, r.account_model, r.account_os)}</td><td>${compare(r.device_model, r.account_model)}</td></tr>
          <tr><td>IP</td><td>${escapeHtml(r.ip || '-')}</td><td>${escapeHtml(r.account_ip || '-')}</td><td>${compare(r.ip, r.account_ip)}</td></tr>` : '';
      return `<div class="card">
        <h3 style="margin-top:0">${escapeHtml(r.username)} ${pending ? badge('#e3f2fd', '#1565c0', '대기') : badge('#f5f5f5', '#888', '처리됨')}</h3>
        <p style="font-size:13px;color:#888">요청 ${formatDate(r.created_at)}${found ? ` · 가입 ${formatDate(r.account_created_at)} · 최근 로그인 ${formatDate(r.account_last_login)}` : ''}</p>
        ${r.message ? `<p style="white-space:pre-wrap">${escapeHtml(r.message)}</p>` : ''}
        ${r.reply_email ? `<p>답장: <a href="mailto:${encodeURIComponent(r.reply_email)}">${escapeHtml(r.reply_email)}</a></p>` : ''}
        ${found
          ? `<table><tr><th></th><th>요청한 기기</th><th>계정 기록</th><th>비교</th></tr>${compareRows}</table>`
          : '<p style="color:#c62828">이 아이디의 계정이 없습니다.</p>'}
        <div style="display:flex;gap:8px;margin-top:12px;flex-wrap:wrap">
          ${found ? `<a href="${userUrl}" class="btn btn-secondary">유저 상세</a>` : ''}
          ${pending && found && r.account_has_password ? `<form method="POST" action="${userUrl}/reset-password" target="_blank"
              onsubmit="return confirm('${jsEscape(r.account_nickname)} 유저의 비밀번호를 임시 비밀번호로 바꿉니다.')">
              <button type="submit" class="btn btn-primary">임시 비밀번호 발급</button></form>` : ''}
          ${pending ? `<form method="POST" action="/tc-backstage/recovery/${r.id}/done"
              onsubmit="return confirm('처리 완료로 바꾸면 답장 주소·IP·토큰이 지워집니다.')">
              <button type="submit" class="btn btn-secondary">처리 완료</button></form>` : ''}
        </div>
      </div>`;
    };
    const content = `
      <p style="font-size:13px;color:#888">토큰 일치는 원래 쓰던 기기라는 강한 증거입니다. 불일치는 앱 재설치·기기 변경일 수도 있습니다. IP 는 참고만 하세요. 30일 지난 요청은 지워집니다.</p>
      ${rows.length ? rows.map(card).join('') : '<div class="card"><div class="empty">요청이 없습니다</div></div>'}`;
    return html(res, layout('계정 복구', content, 'recovery'));
  }

  // Temporary password for someone who wrote to support. Rendered in the POST
  // response rather than redirected to, so it never lands in a URL or a log.
  const resetPwMatch = pathname.match(/^\/tc-backstage\/users\/([^/]+)\/reset-password$/);
  if (resetPwMatch && method === 'POST') {
    const nickname = decodeURIComponent(resetPwMatch[1]);
    const result = await resetPasswordByAdmin(nickname);
    const back = `<a href="/tc-backstage/users/${encodeURIComponent(nickname)}" class="btn btn-secondary">유저 상세로</a>`;
    const content = result.success
      ? `<div class="card">
          <h3>임시 비밀번호</h3>
          <p>계정명 <strong>${escapeHtml(result.username)}</strong></p>
          <p style="font-size:24px;font-weight:700;font-family:monospace;user-select:all">${escapeHtml(result.password)}</p>
          <p style="color:#888;font-size:13px">이 화면을 벗어나면 다시 볼 수 없습니다. 본인에게 전달하고, 로그인 후 설정에서 바꾸라고 안내해 주세요.</p>
        </div>${back}`
      : `<div class="card"><p>${result.reason === 'no_password'
          ? '소셜 로그인 전용 계정이라 비밀번호가 없습니다.'
          : '유저를 찾을 수 없습니다.'}</p></div>${back}`;
    return html(res, layout('비밀번호 재발급', content, 'users'));
  }

  // Admin memo
  const memoMatch = pathname.match(/^\/tc-backstage\/users\/([^/]+)\/memo$/);
  if (memoMatch && method === 'POST') {
    const nickname = decodeURIComponent(memoMatch[1]);
    const body = await parseBody(req);
    await setAdminMemo(nickname, (body.memo || '').trim());
    return redirect(res, `/tc-backstage/users/${encodeURIComponent(nickname)}`);
  }

  // Force-remove a profile photo (moderation)
  const clearPhotoMatch = pathname.match(/^\/tc-backstage\/users\/([^/]+)\/clear-photo$/);
  if (clearPhotoMatch && method === 'POST') {
    const nickname = decodeURIComponent(clearPhotoMatch[1]);
    const { oldKey } = await adminClearProfilePhoto(nickname);
    // Kept in storage if any report references it — the report view must still
    // be able to show what was reported.
    if (oldKey && !(await isPhotoKeyReported(oldKey))) {
      await minioClient.deleteProfilePhoto(oldKey); // best-effort
    }
    // Anyone in a room with them is still holding the old URL. Clear it on the
    // live objects and repaint, or the deleted photo stays on screen until
    // those clients happen to reconnect.
    if (wss && lobby) {
      for (const client of wss.clients) {
        if (client.nickname !== nickname) continue;
        client.photoUrl = null;
        const room = client.roomId ? lobby.getRoom(client.roomId) : null;
        const seat = room?.players?.find((p) => p && p.id === client.playerId);
        if (seat) seat.photoUrl = null;
        // Clearing the fields is not enough — without a repaint the deleted
        // photo stays on everyone's screen until some unrelated state change.
        if (room && maintenanceFns.broadcastRoomState) {
          maintenanceFns.broadcastRoomState(client.roomId);
          if (room.game && maintenanceFns.sendGameStateToAll) {
            maintenanceFns.sendGameStateToAll(client.roomId);
          }
        }
      }
    }
    // Only same-origin paths, so ?back= can't be turned into an open redirect.
    const back = url.searchParams.get('back');
    const dest = back && back.startsWith('/tc-backstage/')
      ? back
      : `/tc-backstage/users/${encodeURIComponent(nickname)}`;
    return redirect(res, dest);
  }

  // Write a title from the console. Same live repaint as the clear path: the
  // seats around them are holding the old one.
  const setTitleMatch = pathname.match(/^\/tc-backstage\/users\/([^/]+)\/set-title$/);
  if (setTitleMatch && method === 'POST') {
    const nickname = decodeURIComponent(setTitleMatch[1]);
    const body = await parseBody(req);
    const checked = validateAdminTitle(body.title || '', body.color || 'rose');
    if (!checked.ok) {
      return redirect(res, `/tc-backstage/users/${encodeURIComponent(nickname)}?err=${encodeURIComponent(checked.reason)}`);
    }
    const result = await setCustomTitleByAdmin(nickname, checked.text, checked.color);
    if (result.success && wss && lobby) {
      for (const client of wss.clients) {
        if (client.nickname !== nickname) continue;
        client.titleKey = result.titleKey;
        client.titleName = result.titleName;
        const room = client.roomId ? lobby.getRoom(client.roomId) : null;
        const seat = room?.players?.find((p) => p && p.id === client.playerId);
        if (seat) {
          seat.titleKey = result.titleKey;
          seat.titleName = result.titleName;
        }
        if (room && maintenanceFns.broadcastRoomState) {
          maintenanceFns.broadcastRoomState(client.roomId);
          if (room.game && maintenanceFns.sendGameStateToAll) {
            maintenanceFns.sendGameStateToAll(client.roomId);
          }
        }
      }
    }
    const backTo = url.searchParams.get('back');
    return redirect(res, backTo && backTo.startsWith('/tc-backstage/')
      ? backTo
      : `/tc-backstage/users/${encodeURIComponent(nickname)}`);
  }

  // Clear a user-written title. The entitlement is left alone on purpose —
  // this is "that text has to go", not a refund; they can write another one,
  // and repeat offenders are handled by ban/chat-ban like anywhere else.
  const clearTitleMatch = pathname.match(/^\/tc-backstage\/users\/([^/]+)\/clear-title$/);
  if (clearTitleMatch && method === 'POST') {
    const nickname = decodeURIComponent(clearTitleMatch[1]);
    await clearCustomTitle(nickname);
    // Everyone in a room with them still has the old title on screen; clear the
    // live objects and repaint, same as the photo path.
    if (wss && lobby) {
      for (const client of wss.clients) {
        if (client.nickname !== nickname) continue;
        client.titleKey = null;
        client.titleName = null;
        const room = client.roomId ? lobby.getRoom(client.roomId) : null;
        const seat = room?.players?.find((p) => p && p.id === client.playerId);
        if (seat) {
          seat.titleKey = null;
          seat.titleName = null;
        }
        if (room && maintenanceFns.broadcastRoomState) {
          maintenanceFns.broadcastRoomState(client.roomId);
          if (room.game && maintenanceFns.sendGameStateToAll) {
            maintenanceFns.sendGameStateToAll(client.roomId);
          }
        }
      }
    }
    const back = url.searchParams.get('back');
    const dest = back && back.startsWith('/tc-backstage/')
      ? back
      : `/tc-backstage/users/${encodeURIComponent(nickname)}`;
    return redirect(res, dest);
  }

  // Ban user (delete account)
  const banMatch = pathname.match(/^\/tc-backstage\/users\/([^/]+)\/ban$/);
  if (banMatch && method === 'POST') {
    const nickname = decodeURIComponent(banMatch[1]);
    const del = await deleteUser(nickname);
    // Same as the user-initiated path: the key dies with the row, so the object
    // has to go now or it is orphaned in the bucket forever.
    if (del?.photoKey && !(await isPhotoKeyReported(del.photoKey))) {
      await minioClient.deleteProfilePhoto(del.photoKey);
    }
    return redirect(res, '/tc-backstage/users');
  }

  // Push notification
  const pushMatch = pathname.match(/^\/tc-backstage\/users\/([^/]+)\/push$/);
  if (pushMatch && method === 'POST') {
    const nickname = decodeURIComponent(pushMatch[1]);
    const body = await parseBody(req);
    const user = await getUserDetail(nickname);
    const redirectBase = `/tc-backstage/users/${encodeURIComponent(nickname)}`;
    if (!user || !user.fcm_token) {
      return redirect(res, `${redirectBase}?push=fail&reason=no+FCM+token`);
    }
    if (user.push_enabled === false) {
      return redirect(res, `${redirectBase}?push=fail&reason=${encodeURIComponent('사용자 알림이 비활성화되어 있어 전송할 수 없습니다')}`);
    }
    if (sendPushNotification) {
      const result = await sendPushNotification(user.fcm_token, body.title || '', body.body || '',
        { kind: 'admin_direct', event: 'direct', nickname,
          actor: sessionInfo.session.username || 'admin' });
      if (result.success) {
        return redirect(res, `${redirectBase}?push=ok`);
      } else {
        return redirect(res, `${redirectBase}?push=fail&reason=${encodeURIComponent(result.message || 'unknown')}`);
      }
    }
    return redirect(res, `${redirectBase}?push=fail&reason=not+configured`);
  }

  // ===== Shop Management =====
  // Who bought what, when — across everyone. The per-user version of this is
  // on each user's detail page; this is the same log without the user filter
  // fixed, which is what answers "did that item actually sell" and "what did
  // this person spend on".
  // ── 운영자 우편함 ────────────────────────────────────────────────────
  //
  // The one thing the staff could not do: start a conversation. Inquiries are
  // opened by the player, notices are the same text for everybody, and a DM
  // needs the two accounts to be friends first (see the friends-only guard in
  // handleSendDm) — which a disciplinary notice obviously cannot rely on.
  //
  // A letter is per-person state — read, claimed — which is what separates it
  // from a notice, and it can carry a payout, which is what separates it from
  // an inquiry reply.
  // ───────── 미션 · 토큰 ─────────
  // 사이드바에 "미션" 묶음을 따로 두고, 화면마다 주소를 나눈다.
  //   /missions 현황 · /missions/manage 미션 관리 · /missions/shop 토큰 상점
  //   /missions/grant 토큰 지급·회수 · /missions/ledger 토큰 장부
  const MISSION_PAGES = {
    '/tc-backstage/missions': 'overview',
    '/tc-backstage/missions/manage': 'manage',
    '/tc-backstage/missions/shop': 'shop',
    '/tc-backstage/missions/grant': 'grant',
    '/tc-backstage/missions/ledger': 'ledger',
  };
  const missionBase = (page) => (page === 'overview' ? '/tc-backstage/missions' : `/tc-backstage/missions/${page}`);
  if (MISSION_PAGES[pathname] && method === 'GET') {
    const page = MISSION_PAGES[pathname];
    const notice = url.searchParams.get('msg');
    const failed = url.searchParams.get('r') === 'fail';
    const L = missionLabels;
    const defs = missions.defs;
    const pct = (a, b) => (b > 0 ? Math.round((a / b) * 100) : null);
    const pctText = (a, b) => (b > 0 ? `${Math.round((a / b) * 100)}%` : '-');
    const input = 'padding:7px 10px;border:1px solid #d8d4cb;border-radius:8px;font-size:13px;background:#fff';
    const tierColor = { 1: '#2e8b57', 2: '#3e7fd6', 3: '#c0563f' };
    const tierChip = (t) => `<span class="badge" style="background:${tierColor[t] || '#888'};color:#fff">${L.TIER_LABEL_KO[t] || t}</span>`;
    const gameIcon = { tichu: '🀄', mighty: '♠', skull_king: '☠', love_letter: '✉' };
    const sectionTitle = (text, sub = '') => `<div style="display:flex;align-items:baseline;gap:10px;margin:26px 0 10px"><h2 style="font-size:17px;font-weight:800">${text}</h2>${sub ? `<span class="muted" style="font-size:12.5px">${sub}</span>` : ''}</div>`;
    const note = (text) => `<div class="soft-panel" style="margin-bottom:16px;font-size:13px;line-height:1.7;color:#4a4f57">${text}</div>`;
    const bar = (value, color = '#0f6c5c') => `<div style="display:flex;align-items:center;gap:8px"><div style="flex:1;min-width:60px;height:8px;border-radius:999px;background:#ece6dc;overflow:hidden"><div style="height:100%;width:${value ?? 0}%;background:${color}"></div></div><span style="font-size:12.5px;min-width:34px;text-align:right">${value == null ? '-' : `${value}%`}</span></div>`;

    let body = '';
    let title = '';
    let subtitle = '';
    if (page === 'overview') {
      title = '미션 현황';
      subtitle = '오늘 얼마나 참여했고, 어떤 미션이 잘 깨지는지 한눈에 봅니다.';
      const ov = await missions.adminOverview();
      const totalPicked = ov.missions.reduce((n, m) => n + m.picked, 0);
      const totalDone = ov.missions.reduce((n, m) => n + m.done, 0);
      body = `
        ${summaryStrip([
          { label: '오늘 참여한 유저', value: formatNumber(ov.today.pickers_today), meta: `오늘 고른 미션 ${formatNumber(ov.today.picked_today)}개` },
          { label: '오늘 완료된 미션', value: formatNumber(ov.today.done_today) },
          { label: '오늘 지급된 토큰', value: formatNumber(ov.totals.issued_today), valueColor: '#2e8b57' },
          { label: '전체 완료율', value: pctText(totalDone, totalPicked), meta: `고른 ${formatNumber(totalPicked)} · 완료 ${formatNumber(totalDone)}` },
        ])}
        ${summaryStrip([
          { label: '누적 지급 토큰', value: formatNumber(ov.totals.issued_total) },
          { label: '상점에서 쓴 토큰', value: formatNumber(ov.totals.spent_shop) },
          { label: '토큰 보유 유저', value: formatNumber(ov.holders.holders) },
          { label: '아직 안 쓴 토큰', value: formatNumber(ov.holders.outstanding), meta: '모든 유저 잔액 합계' },
        ])}
        ${note('완료율이 너무 낮은 미션은 <b>미션 관리</b>에서 보상을 올리거나 숨기고, 너무 쉽게 깨지는 미션은 보상을 낮추세요. 완료율은 "고른 수 대비 완료"입니다(기간이 지나 만료된 것도 고른 수에 들어갑니다).')}
        ${defs.GAMES.map((g) => `
          ${sectionTitle(`${gameIcon[g] || ''} ${L.GAME_LABEL_KO[g]}`)}
          <div class="table-wrap"><table>
            <tr><th>미션</th><th>난이도</th><th style="text-align:right">보상</th><th style="text-align:right">고른 수</th><th style="text-align:right">완료</th><th style="min-width:150px">완료율</th><th style="text-align:right">진행 중</th></tr>
            ${ov.missions.filter((m) => m.game === g).map((m) => `<tr${m.enabled ? '' : ' style="opacity:.5"'}>
              <td>${escapeHtml(L.MISSION_LABEL_KO[m.key] || m.key)}${m.enabled ? '' : ' <span class="badge" style="background:#eee;color:#666">숨김</span>'}</td>
              <td>${tierChip(m.tier)}</td>
              <td style="text-align:right;font-weight:700">${m.effectiveTokens}</td>
              <td style="text-align:right">${formatNumber(m.picked)}</td>
              <td style="text-align:right;font-weight:700;color:var(--orange-deep)">${formatNumber(m.done)}</td>
              <td>${bar(pct(m.done, m.picked))}</td>
              <td style="text-align:right">${formatNumber(m.active)}</td>
            </tr>`).join('')}
          </table></div>`).join('')}`;
    } else if (page === 'manage') {
      title = '미션 관리';
      subtitle = '게임별로 미션을 켜고 끄고, 보상 토큰을 조정합니다.';
      const ov = await missions.adminOverview();
      const saved = (m) => `<form method="POST" action="/tc-backstage/missions/mission" style="display:flex;gap:10px;align-items:center;justify-content:flex-end;flex-wrap:wrap">
          <input type="hidden" name="key" value="${m.key}">
          <label style="font-size:12.5px;color:#666;display:flex;align-items:center;gap:5px">보상
            <input type="number" name="tokens" min="0" max="100" value="${m.effectiveTokens !== m.tokens ? m.effectiveTokens : ''}" placeholder="${m.tokens}" style="width:64px;${input}"></label>
          <label style="font-size:13px;display:flex;align-items:center;gap:5px;cursor:pointer"><input type="checkbox" name="enabled" value="1" ${m.enabled ? 'checked' : ''}> 노출</label>
          <button type="submit" class="btn btn-primary" style="font-size:12px;padding:6px 14px">저장</button>
        </form>`;
      body = `
        ${note(`<b>노출을 끄면</b> 그 미션은 오늘의 후보에서 빠집니다. 이미 고른 유저의 진행 중인 미션은 그대로 이어집니다.<br>
          <b>보상</b> 칸을 비워 두면 기본값(칸에 흐리게 보이는 숫자)을 씁니다. 바꾸면 이후 완료분부터 적용됩니다.<br>
          <span class="muted">후보는 유저마다 정해져 있어서, 노출을 바꾸면 최대 30초 뒤부터 반영됩니다.</span>`)}
        ${defs.GAMES.map((g) => `
          ${sectionTitle(`${gameIcon[g] || ''} ${L.GAME_LABEL_KO[g]}`)}
          <div class="card" style="padding:0 0 4px">
            ${ov.missions.filter((m) => m.game === g).map((m) => `
              <div style="display:flex;gap:14px;align-items:center;justify-content:space-between;flex-wrap:wrap;padding:12px 4px;border-bottom:1px solid #f0ede6${m.enabled ? '' : ';opacity:.6'}">
                <div style="min-width:240px;flex:1">
                  <div style="font-weight:700;font-size:14px">${escapeHtml(L.MISSION_LABEL_KO[m.key] || m.key)}</div>
                  <div style="margin-top:4px;display:flex;gap:8px;align-items:center;flex-wrap:wrap">${tierChip(m.tier)}
                    <span class="muted" style="font-size:12px">목표 ${m.target} · 기본 보상 ${m.tokens}</span>
                    <span class="muted mono" style="font-size:11px">${m.key}</span></div>
                </div>
                ${saved(m)}
              </div>`).join('')}
          </div>`).join('')}`;
    } else if (page === 'shop') {
      title = '토큰 상점';
      subtitle = '토큰으로만 살 수 있는 상품의 가격과 판매 여부를 정합니다.';
      const ov = await missions.adminOverview();
      const groups = [
        ['room_highlight', '방 목록 강조'],
        ['bubble_basic', '말풍선 스타일 (기본)'],
        ['bubble_premium', '말풍선 스타일 (상위)'],
      ];
      body = `
        ${note(`토큰은 돈·골드로 살 수 없고 미션으로만 얻습니다. 전부 <b>기간제</b>이고 기간은 상품마다 다릅니다(각 상품 줄의 ‘기간’). 다시 사면 그 상품의 기간만큼 늘어납니다.<br>
          <b>판매 중지</b>로 바꾸면 상점 목록에서 사라지지만, 이미 산 유저는 남은 기간 동안 계속 씁니다. 가격을 바꾸면 이후 구매부터 적용됩니다.`)}
        ${groups.map(([kind, label]) => `
          ${sectionTitle(label)}
          <div class="card" style="padding:0 0 4px">
            ${ov.products.filter((p) => p.kind === kind).map((p) => `
              <div style="display:flex;gap:14px;align-items:center;justify-content:space-between;flex-wrap:wrap;padding:12px 4px;border-bottom:1px solid #f0ede6${p.enabled ? '' : ';opacity:.6'}">
                <div style="min-width:220px;flex:1">
                  <div style="font-weight:700;font-size:14px">${escapeHtml((L.PRODUCT_LABEL_KO[p.key] || p.key).split(' · ')[1] || p.key)}</div>
                  <div class="muted" style="font-size:12px;margin-top:4px">기본 ${p.price}토큰 · 기간 ${p.days}일 · 구매 ${formatNumber(p.buys)}회 · 쓰인 토큰 ${formatNumber(p.spent)} <span class="mono" style="font-size:11px">${p.key}</span></div>
                </div>
                <form method="POST" action="/tc-backstage/missions/product" style="display:flex;gap:10px;align-items:center;flex-wrap:wrap">
                  <input type="hidden" name="key" value="${p.key}">
                  <label style="font-size:12.5px;color:#666;display:flex;align-items:center;gap:5px">가격
                    <input type="number" name="price" min="1" max="100000" value="${p.effectivePrice !== p.price ? p.effectivePrice : ''}" placeholder="${p.price}" style="width:76px;${input}"></label>
                  <label style="font-size:13px;display:flex;align-items:center;gap:5px;cursor:pointer"><input type="checkbox" name="enabled" value="1" ${p.enabled ? 'checked' : ''}> 판매 중</label>
                  <button type="submit" class="btn btn-primary" style="font-size:12px;padding:6px 14px">저장</button>
                </form>
              </div>`).join('')}
          </div>`).join('')}`;
    } else if (page === 'grant') {
      title = '토큰 지급 · 회수';
      subtitle = '유저에게 토큰을 직접 주거나 거둡니다. 유저 목록에서도 바로 지급할 수 있어요.';
      const target = (url.searchParams.get('nickname') || '').trim();
      const summary = target ? await missions.adminUserSummary(target) : null;
      body = `
        ${note('닉네임은 쉼표나 줄바꿈으로 여러 명 적을 수 있습니다. 양수는 <b>지급</b>, 음수는 <b>회수</b>(잔액 아래로는 내려가지 않음). 누가 왜 했는지가 토큰 장부에 남습니다.')}
        <div class="card">
          <h3>지급 · 회수</h3>
          <form method="POST" action="/tc-backstage/missions/grant" style="display:grid;gap:14px;max-width:560px"
                onsubmit="return confirm('입력한 내용대로 토큰을 지급·회수할까요?')">
            <label style="font-size:13px;font-weight:700">닉네임<br><textarea name="nicknames" rows="3" required placeholder="닉네임1, 닉네임2" style="width:100%;margin-top:5px;${input}">${escapeHtml(target)}</textarea></label>
            <label style="font-size:13px;font-weight:700">수량 <span class="muted" style="font-weight:400">(회수는 음수)</span><br><input type="number" name="amount" required placeholder="예: 10 또는 -5" style="width:180px;margin-top:5px;${input}"></label>
            <label style="font-size:13px;font-weight:700">사유 메모 <span class="muted" style="font-weight:400">(장부에 남음)</span><br><input type="text" name="memo" maxlength="50" placeholder="예: 이벤트 보상, 오지급 회수" style="width:100%;margin-top:5px;${input}"></label>
            <label style="font-size:13px;display:flex;align-items:center;gap:6px"><input type="checkbox" name="send_push" value="1" checked> 지급할 때 알림 푸시 보내기</label>
            <div><button type="submit" class="btn btn-primary">실행</button></div>
          </form>
        </div>
        ${sectionTitle('유저 토큰 조회')}
        <div class="card">
          <form method="GET" action="/tc-backstage/missions/grant" style="display:flex;gap:8px;align-items:center;margin-bottom:14px">
            <input type="text" name="nickname" value="${escapeHtml(target)}" placeholder="닉네임" style="${input}">
            <button type="submit" class="btn btn-secondary">조회</button>
          </form>
          ${summary ? `
            <div class="fact"><span class="k">잔액</span><span class="v">${formatNumber(summary.balance)}</span></div>
            <div class="fact"><span class="k">누적 획득</span><span class="v">${formatNumber(summary.totalEarned)}</span></div>
            <div class="fact"><span class="k">진행 중 미션</span><span class="v" style="text-align:right">${summary.active.length
              ? summary.active.map((a) => `${escapeHtml(L.MISSION_LABEL_KO[a.mission_key] || a.mission_key)} <span class="muted">(${a.progress}/${a.target}, ~${a.expires_day})</span>`).join('<br>')
              : '없음'}</span></div>
            <div class="fact"><span class="k">보유 상품</span><span class="v" style="text-align:right">${summary.owned.length
              ? summary.owned.map((o) => `${escapeHtml(L.PRODUCT_LABEL_KO[o.product_key] || o.product_key)} <span class="muted">(~${formatDate(o.expires_at).slice(0, 12)})</span>`).join('<br>')
              : '없음'}</span></div>
            <p style="margin-top:12px;font-size:13px"><a href="/tc-backstage/users/${encodeURIComponent(target)}">유저 상세</a> ·
              <a href="/tc-backstage/missions/ledger?nickname=${encodeURIComponent(target)}">이 유저의 장부</a></p>`
            : '<div class="muted" style="font-size:13px">닉네임을 입력하면 잔액과 진행 상황을 보여 줍니다.</div>'}
        </div>`;
    } else {
      title = '토큰 장부';
      subtitle = '토큰이 언제 누구에게 왜 오갔는지의 기록입니다.';
      const nickname = (url.searchParams.get('nickname') || '').trim().slice(0, 50);
      const reason = L.REASON_LABEL_KO[url.searchParams.get('reason')] ? url.searchParams.get('reason') : '';
      const pg = parseInt(url.searchParams.get('page') || '1', 10) || 1;
      const data = await missions.adminLedger({ nickname, reason, page: pg, limit: 50 });
      const qs = (extra = {}) => new URLSearchParams({ ...(nickname ? { nickname } : {}), ...(reason ? { reason } : {}), ...extra }).toString();
      const pages = Math.max(1, Math.ceil(data.total / data.limit));
      body = `
        <div class="card">
          <form method="GET" action="/tc-backstage/missions/ledger" style="display:flex;gap:8px;align-items:center;flex-wrap:wrap;margin-bottom:14px">
            <input type="text" name="nickname" value="${escapeHtml(nickname)}" placeholder="닉네임" style="${input}">
            <select name="reason" style="${input}">
              <option value="">전체 사유</option>
              ${Object.entries(L.REASON_LABEL_KO).map(([k, v]) => `<option value="${k}"${k === reason ? ' selected' : ''}>${v}</option>`).join('')}
            </select>
            <button type="submit" class="btn btn-secondary">검색</button>
            <span class="muted" style="font-size:12.5px">총 ${formatNumber(data.total)}건</span>
          </form>
          <div class="table-wrap"><table>
            <tr><th>시각</th><th>닉네임</th><th style="text-align:right">증감</th><th>사유</th><th>상세</th></tr>
            ${data.rows.length ? data.rows.map((r) => `<tr>
              <td style="white-space:nowrap">${formatDate(r.created_at)}</td>
              <td><a href="/tc-backstage/users/${encodeURIComponent(r.nickname)}">${escapeHtml(r.nickname)}</a></td>
              <td style="text-align:right;font-weight:700;color:${r.delta > 0 ? '#2e8b57' : '#c0563f'}">${r.delta > 0 ? '+' : ''}${r.delta}</td>
              <td>${L.REASON_LABEL_KO[r.reason] || escapeHtml(r.reason)}</td>
              <td class="muted" style="font-size:12.5px">${escapeHtml(
                r.reason === 'mission' ? (L.MISSION_LABEL_KO[r.ref] || r.ref || '')
                : r.reason === 'shop' ? (L.PRODUCT_LABEL_KO[r.ref] || r.ref || '')
                : (r.ref || ''))}</td>
            </tr>`).join('') : '<tr><td colspan="5" class="empty">장부가 비어 있습니다</td></tr>'}
          </table></div>
          <div class="pagination">
            ${pg > 1 ? `<a href="/tc-backstage/missions/ledger?${qs({ page: String(pg - 1) })}">이전</a>` : ''}
            <a class="active">${pg} / ${pages}</a>
            ${pg < pages ? `<a href="/tc-backstage/missions/ledger?${qs({ page: String(pg + 1) })}">다음</a>` : ''}
          </div>
        </div>`;
    }

    const content = `
      ${pageHeader(title, subtitle)}
      ${notice ? `<div class="card" style="background:${failed ? '#ffebee' : '#e8f5e9'};border-left:4px solid ${failed ? '#c62828' : '#2e7d32'};margin-bottom:14px;font-weight:600;padding:12px 14px;white-space:pre-line">${escapeHtml(notice)}</div>` : ''}
      ${body}`;
    return html(res, layout(title, content, `missions-${page}`));
  }

  if (pathname === '/tc-backstage/missions/mission' && method === 'POST') {
    const body = await parseBody(req);
    const r = await missions.adminSetMission(
      String(body.key || ''),
      { enabled: body.enabled === '1', tokens: body.tokens },
      sessionInfo.session.username || 'admin',
    );
    return redirect(res, `${missionBase('manage')}?r=${r.success ? 'ok' : 'fail'}&msg=${encodeURIComponent(r.success ? '저장했습니다.' : `저장하지 못했습니다 (${r.reason})`)}`);
  }

  if (pathname === '/tc-backstage/missions/product' && method === 'POST') {
    const body = await parseBody(req);
    const r = await missions.adminSetProduct(
      String(body.key || ''),
      { enabled: body.enabled === '1', price: body.price },
      sessionInfo.session.username || 'admin',
    );
    return redirect(res, `${missionBase('shop')}?r=${r.success ? 'ok' : 'fail'}&msg=${encodeURIComponent(r.success ? '저장했습니다.' : `저장하지 못했습니다 (${r.reason})`)}`);
  }

  if (pathname === '/tc-backstage/missions/grant' && method === 'POST') {
    const body = await parseBody(req);
    const amount = parseInt(body.amount, 10);
    const nicknames = [...new Set(String(body.nicknames || '').split(/[,\n]/).map((n) => n.trim()).filter(Boolean))].slice(0, 100);
    const memo = String(body.memo || '').trim();
    // 유저 목록·상세에서 바로 지급할 때는 그 화면으로 되돌아간다.
    const back = typeof body.back === 'string' && body.back.startsWith('/tc-backstage/users') ? body.back : null;
    // 결과는 어느 화면으로 돌아가든 함께 간다.
    //
    // 전에는 back 이 있으면 ok 와 msg 를 버렸다. 그래서 10토큰 가진 사람에게
    // -50 을 넣으면 insufficient 로 거절된 뒤 조용히 유저 화면으로 돌아왔고,
    // 잔액이 그대로인 것이 성공과 구분되지 않았다. 아래에서 공들여 만든
    // REASONS 와 lines 가 그 경로에서는 통째로 버려지고 있었다.
    const done = (ok, msg) => {
      if (back) {
        const sep = back.includes('?') ? '&' : '?';
        return redirect(res,
          `${back}${sep}tokenGrant=${ok ? 'ok' : 'fail'}&msg=${encodeURIComponent(msg)}`);
      }
      return redirect(res, `${missionBase('grant')}?r=${ok ? 'ok' : 'fail'}&msg=${encodeURIComponent(msg)}`);
    };
    if (!nicknames.length || !Number.isFinite(amount) || amount === 0) {
      return done(false, '닉네임과 0이 아닌 수량을 입력하세요.');
    }
    const REASONS = {
      no_user: '없는 닉네임', bad_amount: '수량 오류', too_large: '수량이 너무 큼(10만 이하)',
      insufficient: '회수할 잔액 부족', error: '처리 오류',
    };
    const admin = sessionInfo.session.username || 'admin';
    const lines = [];
    let okCount = 0;
    for (const nickname of nicknames) {
      const r = await missions.adminGrant(nickname, amount, memo, admin);
      if (r.success) {
        okCount++;
        lines.push(`✓ ${nickname}: ${amount > 0 ? '+' : ''}${amount} → 잔액 ${r.balance}`);
        // 지급일 때만 알린다(회수 푸시는 유저를 놀라게 한다). 푸시가 실패해도 지급은 이미 끝났다.
        if (amount > 0 && body.send_push === '1' && sendPushNotification) {
          try {
            const user = await getUserDetail(nickname);
            if (user && user.fcm_token && user.push_enabled !== false) {
              await sendPushNotification(
                user.fcm_token,
                '미션 토큰이 지급되었어요',
                `+${amount.toLocaleString()} 토큰이 지급되었어요. 토큰 상점에서 확인해보세요.`,
                { event: 'token_grant', nickname, actor: admin },
              );
            }
          } catch (e) {
            console.error('[ADMIN] token-grant push failed:', e.message);
          }
        }
      } else {
        lines.push(`✗ ${nickname}: ${REASONS[r.reason] || r.reason}`);
      }
    }
    return done(okCount === nicknames.length, lines.join('\n'));
  }

  if (pathname === '/tc-backstage/mail' && method === 'GET') {
    const page = parseInt(url.searchParams.get('page')) || 1;
    const data = await listMail({ page, limit: 25 });
    const items = await getAllShopItemsAdmin();
    const notice = url.searchParams.get('msg');
    const failed = url.searchParams.get('r') === 'fail';
    const preset = url.searchParams.get('to') || '';

    const rows = data.rows.map((m) => {
      const reward = m.reward_gold > 0
        ? `<b>${formatNumber(m.reward_gold)}</b> 골드`
        : m.reward_item_key
        ? `${escapeHtml(m.item_name_ko || m.reward_item_key)}${m.reward_days ? ` (${m.reward_days}일)` : ''}`
        : '<span class="muted">없음</span>';
      const target = m.target_kind === 'all'
        ? '<span class="badge" style="background:#ede7f6;color:#4527a0">전체</span>'
        : escapeHtml(m.target_note || '-');
      const deadline = m.expires_at
        ? `${formatDate(m.expires_at)}${new Date(m.expires_at) < new Date()
            ? ' <span class="badge" style="background:#ffebee;color:#c62828">마감</span>' : ''}`
        : '<span class="muted">없음</span>';
      return `<tr>
        <td><a href="/tc-backstage/mail/${m.id}">${m.id}</a></td>
        <td>
          <div style="font-weight:700">${escapeHtml(m.title)}</div>
          <div class="muted" style="font-size:12px">${escapeHtml(
            m.body.length > 60 ? `${m.body.slice(0, 60)}…` : m.body)}</div>
          ${m.sender_name
            ? `<div style="font-size:11px;color:#6a1b9a">보내는 사람: ${escapeHtml(m.sender_name)}</div>`
            : ''}
        </td>
        <td style="font-size:12.5px">${target}</td>
        <td>${reward}</td>
        <td style="font-size:12.5px">${deadline}</td>
        <td style="text-align:right">${formatNumber(m.recipients)}</td>
        <td style="text-align:right">${formatNumber(m.read_count)}</td>
        <td style="text-align:right;font-weight:700;color:var(--orange-deep)">${formatNumber(m.claimed_count)}</td>
        <td style="font-size:12px;color:#888">${escapeHtml(m.created_by || '-')}<br>${formatDate(m.created_at)}</td>
      </tr>`;
    }).join('');

    const content = `
      ${pageHeader('운영자 우편함',
        `운영진이 먼저 보내는 편지입니다. 공지와 달리 <b>받는 사람마다 읽음·수령이 따로</b> 남고, 골드나 아이템을 담아 보낼 수 있습니다.
         제재 안내나 개별 사과처럼 상대의 수락 없이 반드시 전해야 하는 연락에 쓰세요 — 친구 DM 은 서로 친구여야만 갑니다.`)}
      ${notice ? `<div class="card" style="background:${failed ? '#ffebee' : '#e8f5e9'};border-left:4px solid ${failed ? '#c62828' : '#2e7d32'};margin-bottom:14px;font-weight:600">${escapeHtml(notice)}</div>` : ''}
      <div class="card">
        <h3>편지 쓰기</h3>
        <form method="POST" action="/tc-backstage/mail/send" style="display:grid;gap:13px;margin-top:10px"
              onsubmit="return confirm('보내면 되돌릴 수 없습니다. 보낼까요?')">
          <div style="display:flex;gap:10px;flex-wrap:wrap;align-items:flex-end">
            <div>
              <label style="font-weight:600;display:block;margin-bottom:4px">받는 사람</label>
              <select name="target_kind" style="padding:9px 12px;border:1px solid var(--line);border-radius:9px">
                <option value="list">지정한 사람</option>
                <option value="all">전체 유저</option>
              </select>
            </div>
            <div style="flex:1;min-width:260px">
              <label style="font-weight:600;display:block;margin-bottom:4px">닉네임 (쉼표·줄바꿈으로 여러 명)</label>
              <input type="text" name="nicknames" value="${escapeHtml(preset)}" placeholder="닉네임1, 닉네임2"
                style="width:100%;padding:9px 12px;border:1px solid var(--line);border-radius:9px">
              <div style="font-size:12px;color:var(--muted);margin-top:4px">
                <b>전체 유저</b>를 고르면 이 칸은 무시합니다. 없는 닉네임이 섞여 있으면 발송 후 알려줍니다.
              </div>
            </div>
          </div>
          <div style="display:flex;gap:10px;flex-wrap:wrap;align-items:flex-end">
            <div style="flex:1;min-width:260px">
              <label style="font-weight:600;display:block;margin-bottom:4px">제목</label>
              <input type="text" name="title" required maxlength="200" placeholder="예: 문의하신 건 처리했습니다"
                style="width:100%;padding:9px 12px;border:1px solid var(--line);border-radius:9px">
            </div>
            <div style="min-width:200px">
              <label style="font-weight:600;display:block;margin-bottom:4px">보내는 사람</label>
              <input type="text" name="sender_name" maxlength="60" placeholder="비우면 운영팀 이름"
                style="width:100%;padding:9px 12px;border:1px solid var(--line);border-radius:9px">
              <div style="font-size:12px;color:var(--muted);margin-top:4px">
                비우면 앱이 각 언어로 <b>티츄 온라인 운영팀</b>이라고 보여줍니다.
                여기에 적으면 그 글자 그대로 나갑니다(번역되지 않음).
              </div>
            </div>
          </div>
          <div>
            <label style="font-weight:600;display:block;margin-bottom:4px">내용</label>
            <textarea name="body" required rows="5" placeholder="유저에게 보일 본문입니다."
              style="width:100%;padding:9px 12px;border:1px solid var(--line);border-radius:9px"></textarea>
          </div>
          <div style="display:flex;gap:10px;flex-wrap:wrap">
            <div>
              <label style="font-weight:600;display:block;margin-bottom:4px">골드 첨부</label>
              <input type="number" name="reward_gold" value="0" min="0" step="10"
                style="width:130px;padding:9px 12px;border:1px solid var(--line);border-radius:9px">
            </div>
            <div>
              <label style="font-weight:600;display:block;margin-bottom:4px">또는 아이템</label>
              <select name="reward_item_key" style="padding:9px 12px;border:1px solid var(--line);border-radius:9px">
                <option value="">없음</option>
                ${items.map((i) => `<option value="${escapeHtml(i.item_key)}">${escapeHtml(i.name_ko)}</option>`).join('')}
              </select>
            </div>
            <div>
              <label style="font-weight:600;display:block;margin-bottom:4px">아이템 기간(일)</label>
              <input type="number" name="reward_days" min="1" placeholder="비우면 영구/상품 기본값"
                style="width:170px;padding:9px 12px;border:1px solid var(--line);border-radius:9px">
              <div style="font-size:12px;color:var(--muted);margin-top:4px">
                영구 아이템에 일수를 넣으면 <b>그 기간만 쓰는 체험</b>으로 나갑니다. 비우면 영구.
                이미 영구로 가진 사람에게는 아무 일도 일어나지 않습니다(뺏지 않음).
              </div>
            </div>
            <div>
              <label style="font-weight:600;display:block;margin-bottom:4px">수령 마감 (KST)</label>
              <input type="datetime-local" name="expires_at"
                style="padding:9px 12px;border:1px solid var(--line);border-radius:9px">
            </div>
          </div>
          <div style="display:flex;gap:16px;align-items:center;flex-wrap:wrap">
            <label style="display:flex;gap:6px;align-items:center">
              <input type="checkbox" name="send_push" value="1" checked> 푸시 알림도 함께 보내기
            </label>
            <span style="font-size:12px;color:var(--muted)">
              알림을 꺼둔 유저에게는 편지만 남습니다. 광고가 아니므로 마케팅 수신동의와는 무관합니다.
            </span>
          </div>
          <div><button type="submit" class="btn btn-primary">보내기</button></div>
        </form>
      </div>
      <div class="card" style="margin-top:16px">
        <h3>보낸 편지</h3>
        ${data.rows.length ? `
          <div class="table-wrap"><table>
            <tr><th>ID</th><th>내용</th><th>받는 사람</th><th>첨부</th><th>마감</th>
                <th style="text-align:right">발송</th><th style="text-align:right">읽음</th>
                <th style="text-align:right">수령</th><th>보낸이</th></tr>
            ${rows}
          </table></div>
          ${pagination(data.page, data.total, data.limit, '/tc-backstage/mail')}
        ` : '<div class="empty">보낸 편지가 없습니다</div>'}
      </div>
    `;
    return html(res, layout('운영자 우편함', content, 'mail'));
  }

  if (pathname === '/tc-backstage/mail/send' && method === 'POST') {
    const body = await parseBody(req);
    const targetKind = body.target_kind === 'all' ? 'all' : 'list';
    const nicknames = String(body.nicknames || '')
      .split(/[,\n]/).map((n) => n.trim()).filter(Boolean);
    if ((parseInt(body.reward_gold, 10) || 0) > 0 && body.reward_item_key) {
      return redirect(res, '/tc-backstage/mail?r=fail&msg='
        + encodeURIComponent('골드와 아이템은 함께 담을 수 없습니다. 하나만 고르세요.'));
    }
    const result = await sendMail({
      title: body.title, body: body.body,
      rewardGold: body.reward_gold,
      rewardItemKey: body.reward_item_key || null,
      rewardDays: body.reward_days || null,
      expiresAt: parseKstDateTimeInput(body.expires_at),
      targetKind, nicknames,
      senderName: body.sender_name,
      createdBy: sessionInfo.session.username || 'admin',
    });
    if (!result.success) {
      return redirect(res, '/tc-backstage/mail?r=fail&msg='
        + encodeURIComponent(result.message || '보내지 못했습니다.'));
    }

    // 지금 접속 중인 받는 사람에게는 앱이 우편함을 다시 불러오도록 알린다. 이게 없으면
    // 우편이 도착해도 로그인할 때나 우편함을 열 때까지 뱃지가 안 뜬다(푸시를 꺼 둔 사람은
    // 도착한 줄도 모른다). 편지는 이미 저장됐으니 이 알림이 실패해도 발송은 성공이다.
    try {
      const targetSet = new Set(result.targets || []);
      if (wss && targetSet.size > 0) {
        const note = JSON.stringify({ type: 'mail_arrived' });
        for (const client of wss.clients) {
          if (client.readyState === 1 && client.nickname && targetSet.has(client.nickname)) {
            client.send(note);
          }
        }
      }
    } catch (e) {
      console.error('[ADMIN] mail_arrived notify failed:', e.message);
    }

    // The letter is already saved; the notification is a courtesy on top. A
    // push failure must therefore never read as a failed send.
    //
    // 그래서 이 구간은 통째로 감싼다. 히스토리 기록이나 수신자 저장이
    // 실패해도 예외가 라우트까지 올라가면 운영자는 "우편 발송 실패" 로
    // 읽고 다시 보낸다 — 편지는 이미 갔으므로 같은 우편이 두 번 간다.
    // 어디까지 갔는지는 알려준다: 푸시가 나갔는데 기록만 실패한 것과
    // 아예 못 보낸 것은 다시 보낼지 말지가 갈리는 차이다.
    let pushNote = '';
    if (body.send_push === '1' && sendBroadcastPush) {
      let pushSent = false;
      try {
        const tokens = await getMailPushTokens(result.targets);
        if (tokens.length === 0) {
          pushNote = ' 알림을 켠 대상이 없어 푸시는 보내지 않았습니다.';
        } else {
          // 단체 발송과 같은 절차를 밟는다. 예전에는 여기서 곧장 쏘기만 해서,
          // 우편과 함께 나간 푸시는 푸시 히스토리에 아예 남지 않았고 열람도
          // 영영 0 이었다 — 히스토리는 "유저에게 나간 모든 알림" 을 보여주는
          // 자리다. 행을 먼저 넣는 이유는 그 id 를 페이로드에 실어야 하기
          // 때문이다(탭이 돌아올 때 들고 오는 게 그 id 다).
          // 유저에게 보이는 문구다. 관리자 화면 메뉴 이름("운영자 우편함")을
          // 그대로 쓰고 있었는데, 앱에는 그냥 "우편함" 으로 있다 — 알림을
          // 받은 사람이 없는 메뉴를 찾게 된다.
          const pushBody = '우편함에서 확인하세요.';
          const historyId = await insertPushHistory({
            adminUsername: sessionInfo.session.username || 'admin',
            title: body.title,
            body: pushBody,
            targetFilter: `mail:${result.id}`,
            totalSent: tokens.length,
            successCount: 0,
            failCount: 0,
            invalidTokens: 0,
          });
          const push = await sendBroadcastPush(
            tokens, body.title, pushBody,
            { type: 'mail', mailId: result.id, pushId: historyId });
          pushSent = true;
          await markFcmTokensInvalid(push.invalidUserIds || []);
          await updatePushHistoryCounts(historyId, {
            successCount: push.successCount,
            failCount: push.failCount,
            invalidTokens: (push.invalidUserIds || []).length,
          });
          const byId = {};
          for (const row of tokens) byId[row.id] = row.nickname;
          const recipients = (push.results || []).map((r) => ({
            userId: r.userId,
            nickname: byId[r.userId] || 'unknown',
            status: r.invalid ? 'invalid_token' : (r.success ? 'success' : 'fail'),
          }));
          if (recipients.length > 0) await insertPushRecipients(historyId, recipients);
          pushNote = ` 푸시 ${formatNumber(push.successCount)}명 전송`
            + (push.failCount ? ` (실패 ${formatNumber(push.failCount)})` : '') + '.';
        }
      } catch (err) {
        console.error('mail push error:', err);
        pushNote = pushSent
          ? ' 푸시는 나갔지만 발송 기록에 실패했습니다 (다시 보내지 마세요).'
          : ' 편지는 저장됐지만 푸시는 보내지 못했습니다.';
      }
    }
    const missNote = result.missing?.length
      ? ` 없는 닉네임: ${result.missing.join(', ')}.` : '';
    return redirect(res, '/tc-backstage/mail?r=ok&msg='
      + encodeURIComponent(`${formatNumber(result.sent)}명에게 보냈습니다.${missNote}${pushNote}`));
  }

  const mailDetailMatch = pathname.match(/^\/tc-backstage\/mail\/(\d+)$/);
  if (mailDetailMatch && method === 'GET') {
    const detail = await getMailDetail(parseInt(mailDetailMatch[1], 10));
    if (!detail) {
      return redirect(res, '/tc-backstage/mail?r=fail&msg=' + encodeURIComponent('없는 편지입니다.'));
    }
    const { mail, recipients } = detail;
    const readCount = recipients.filter((r) => r.read_at).length;
    const claimedCount = recipients.filter((r) => r.claimed_at).length;
    const content = `
      ${pageHeader(`편지 #${mail.id}`, escapeHtml(mail.title))}
      <div class="card">
        <div style="white-space:pre-wrap;line-height:1.7">${escapeHtml(mail.body)}</div>
        <div style="margin-top:14px;display:flex;gap:22px;flex-wrap:wrap;font-size:13px">
          <div>받는 사람 <b>${formatNumber(recipients.length)}</b></div>
          <div>읽음 <b>${formatNumber(readCount)}</b></div>
          <div>수령 <b style="color:var(--orange-deep)">${formatNumber(claimedCount)}</b></div>
          <div>보낸이 ${escapeHtml(mail.created_by || '-')}</div>
          <div>표시 이름 ${mail.sender_name
            ? escapeHtml(mail.sender_name)
            : '<span class="muted">운영팀(기본)</span>'}</div>
          <div>${formatDate(mail.created_at)}</div>
        </div>
      </div>
      <div class="card" style="margin-top:14px">
        <h3>받는 사람</h3>
        <div class="table-wrap"><table>
          <tr><th>닉네임</th><th>읽음</th><th>수령</th></tr>
          ${recipients.map((r) => `<tr>
            <td><a href="/tc-backstage/users/${encodeURIComponent(r.nickname)}">${escapeHtml(r.nickname)}</a></td>
            <td style="font-size:12px;color:#888">${r.read_at ? formatDate(r.read_at) : '-'}</td>
            <td style="font-size:12px;color:#888">${r.claimed_at ? formatDate(r.claimed_at) : '-'}</td>
          </tr>`).join('')}
        </table></div>
      </div>
      <form method="POST" action="/tc-backstage/mail/${mail.id}/delete" style="margin-top:14px"
            onsubmit="return confirm('편지를 지우면 받은 사람의 우편함에서도 사라지고, 아직 안 받은 보상은 받을 수 없게 됩니다. 지울까요?')">
        <button class="btn btn-danger">편지 삭제</button>
        <a class="btn btn-secondary" href="/tc-backstage/mail" style="margin-left:8px">목록으로</a>
      </form>
    `;
    return html(res, layout(`편지 #${mail.id}`, content, 'mail'));
  }

  const mailDeleteMatch = pathname.match(/^\/tc-backstage\/mail\/(\d+)\/delete$/);
  if (mailDeleteMatch && method === 'POST') {
    await deleteMail(parseInt(mailDeleteMatch[1], 10));
    return redirect(res, '/tc-backstage/mail?r=ok&msg=' + encodeURIComponent('편지를 지웠습니다.'));
  }

  // ── 마케팅 푸시 캠페인 ───────────────────────────────────────────────
  //
  // Tokens, not an FCM topic. A topic cannot answer any of the three questions
  // this page exists for: how many people it went to, how many opened it, and
  // who is owed the reward. It also puts consent on the device — a withdrawal
  // that fails to reach FCM keeps delivering ads — where here it is one column
  // read at send time.
  if (pathname === '/tc-backstage/campaigns' && method === 'GET') {
    const campaigns = await listPushCampaigns(50);
    const audience = await getMarketingAudience('all');
    const tokenStats = await getFcmTokenStats();
    const confirmStats = await getMarketingConfirmStats();
    const night = isKstNight();
    const notice = url.searchParams.get('msg');
    const failed = url.searchParams.get('r') === 'fail';
    const items = await getAllShopItemsAdmin();
    const templates = await listPushTemplates();

    const statusBadge = (c) => {
      if (c.status === 'sent') return '<span class="badge" style="background:#e8f5e9;color:#2e7d32">발송됨</span>';
      // 'sending' 은 지금 나가는 중이라는 뜻이다. 몇 초면 지나가지만, 그
      // 사이에 발송 버튼이 다시 보이면 전원에게 두 번 나간다.
      if (c.status === 'sending') return '<span class="badge" style="background:#e3f2fd;color:#1565c0">발송 중…</span>';
      if (c.status === 'scheduled') {
        return '<span class="badge" style="background:#fff3e0;color:#ef6c00">예약</span>'
          + `<div style="font-size:11px;color:#ef6c00;margin-top:3px;white-space:nowrap">${formatDate(c.scheduled_at)}</div>`;
      }
      // 초안인데 예약 시각이 남아 있다 — 예약이 실패해 내려왔거나, 손으로
      // 먼저 보내려다 거부된 경우다. 그 시각은 이제 아무 일도 하지 않으므로
      // (틱은 'scheduled' 만 집는다) 지나갔다고 분명히 적어둔다. 안 적으면
      // 가만히 두면 알아서 나가는 줄 알고 기다리게 된다.
      return '<span class="badge" style="background:#f5f5f5;color:#777">작성 중</span>'
        + (c.scheduled_at ? `<div style="font-size:11px;color:#999;margin-top:3px;white-space:nowrap">
            ${formatDate(c.scheduled_at)} 예약이었음<br>(지금은 예약 아님)</div>` : '');
    };

    const rows = campaigns.map((c) => {
      const reward = c.reward_gold > 0
        ? `${formatNumber(c.reward_gold)} 골드`
        : c.reward_item_key
        ? escapeHtml(c.reward_item_key) + (c.reward_days ? ` (${c.reward_days}일)` : '')
        : '<span style="color:#bbb">없음</span>';
      // Open rate against what was actually delivered, not against the
      // audience: a token that FCM rejected never had a chance to be opened,
      // and counting it drags the rate down for a delivery problem.
      const rate = (n) => c.sent > 0 ? `${Math.round((n / c.sent) * 100)}%` : '-';
      return `<tr>
        <td style="font-size:12px;color:#888;white-space:nowrap">${c.sent_at ? formatDate(c.sent_at) : '-'}</td>
        <td>
          <div style="font-weight:700">${escapeHtml(c.title)}</div>
          <div style="font-size:12px;color:#777">${escapeHtml((c.body || '').slice(0, 60))}</div>
          ${templateVarsUsed(`${c.title} ${c.body}`).length
            ? '<div style="font-size:11px;color:#6a5acd;margin-top:3px">받는 사람마다 다르게 나갑니다</div>' : ''}
          ${c.last_send_error ? `<div style="font-size:11.5px;color:#c62828;margin-top:4px;line-height:1.5">
            ⚠ ${escapeHtml(c.last_send_error)}</div>` : ''}
        </td>
        <td>${reward}</td>
        <td>${statusBadge(c)}</td>
        <td style="text-align:right;font-weight:700">${formatNumber(c.sent)}${c.fail_count > 0 ? `<div style="font-size:11px;color:#c62828;font-weight:400">실패 ${formatNumber(c.fail_count)}</div>` : ''}</td>
        <td style="text-align:right;font-weight:700;color:#1565c0">${formatNumber(c.opened)}<div style="font-size:11px;color:#999;font-weight:400">${rate(c.opened)}</div></td>
        <td style="text-align:right;font-weight:700;color:#2e7d32">${formatNumber(c.claimed)}<div style="font-size:11px;color:#999;font-weight:400">${rate(c.claimed)}</div></td>
        <td style="white-space:nowrap">
          <a class="btn btn-secondary" style="font-size:12px;padding:5px 10px" href="/tc-backstage/campaigns/${c.id}">수신자</a>
          ${c.status === 'scheduled' ? `<form method="POST" action="/tc-backstage/campaigns/${c.id}/unschedule" style="display:inline"
                onsubmit="return confirm('${jsEscape(c.title)}\\n\\n예약을 취소합니다. 캠페인은 작성 중으로 남으니 나중에 손으로 보낼 수 있습니다.')">
            <button class="btn btn-secondary" style="font-size:12px;padding:5px 10px">예약 취소</button>
          </form>` : ''}
          ${c.status === 'draft' || c.status === 'scheduled' ? `<form method="POST" action="/tc-backstage/campaigns/${c.id}/send" style="display:inline"
                onsubmit="return confirm('${jsEscape(c.title)}\\n\\n${c.status === 'scheduled'
                  ? `예약(${jsEscape(formatDate(c.scheduled_at))})을 기다리지 않고 지금 `
                  : '지금 '}${formatNumber(audience.length)}명에게 발송합니다. 되돌릴 수 없습니다.')">
            <button class="btn btn-primary" style="font-size:12px;padding:5px 10px">${c.status === 'scheduled' ? '지금 보내기' : '발송'}</button>
          </form>` : ''}
        </td>
      </tr>`;
    }).join('');

    const content = `
      ${pageHeader('마케팅 푸시',
        '수신동의한 사람에게만 나갑니다. 동의 여부는 발송하는 순간 DB 에서 읽으므로, 철회한 사람은 그 즉시 대상에서 빠집니다.'
        + '<br>푸시를 눌러 들어온 사람에게 보상이 자동 지급되고, 몇 명이 눌렀는지·몇 명이 받았는지가 아래에 남습니다.')}
      ${notice ? `<div class="card" style="border-left:4px solid ${failed ? '#c62828' : '#2e7d32'};color:${failed ? '#c62828' : '#2e7d32'};font-weight:700">${escapeHtml(notice)}</div>` : ''}
      ${summaryStrip([
        { label: '수신동의', value: formatNumber(audience.length), meta: '지금 발송 가능한 인원' },
        // Climbs when the notice is not reaching people: it only shows on
        // launch, so an account that never opens the app cannot be told
        // anything. Sending to them while overdue is what the law forbids.
        { label: '2년 재확인 대기', value: formatNumber(confirmStats.due),
          valueColor: confirmStats.due > 0 ? '#c62828' : undefined,
          meta: `동의자 ${formatNumber(confirmStats.opted_in)}명 중 · 앱 실행 시 안내` },
        { label: '살아있는 기기', value: formatNumber(tokenStats.live),
          meta: `앱 삭제 감지 ${formatNumber(tokenStats.dead)}건` },
        { label: '발송 가능 시간', value: night ? '아니오' : '예',
          meta: night ? '21~08시(KST)에는 광고성 푸시를 보내지 않습니다' : '광고 허용 시간대입니다' },
      ])}
      <div class="card">
        <div style="display:flex;gap:16px;align-items:center;flex-wrap:wrap">
          <div style="flex:1;min-width:280px">
            <h3 style="margin:0 0 4px">앱 삭제 감지</h3>
            <div style="font-size:12.5px;color:var(--muted);line-height:1.6">
              저장된 토큰이 아직 살아있는지 FCM 에 물어봅니다. <b>아무것도 전송되지 않습니다</b> —
              검증 전용(dry run) 이라 알림도, 데이터 메시지도, 기기를 깨우는 일도 없습니다.<br>
              앱을 지운 기기는 토큰이 죽은 것으로 표시되고 이후 발송 대상에서 빠집니다.
              <b>계정은 그대로 둡니다.</b> 다시 설치해 새 토큰이 올라오면 자동으로 되살아납니다.<br>
              구글이 자체 전송 실패를 겪은 뒤에야 죽은 토큰으로 바꾸므로 <b>실제 삭제보다 늦게 잡힙니다</b>.
              ${tokenStats.last_death ? `마지막 감지: ${formatDate(tokenStats.last_death)}` : ''}
            </div>
          </div>
          <form method="POST" action="/tc-backstage/campaigns/probe-tokens"
                onsubmit="return confirm('저장된 토큰 ${formatNumber(tokenStats.live)}개를 검사합니다. 전송되는 것은 없습니다.')">
            <button class="btn btn-primary">지금 검사</button>
          </form>
        </div>
      </div>
      ${night ? `<div class="card" style="border-left:4px solid #ef6c00;color:#ef6c00;line-height:1.6">
        지금은 <b>야간(21~08시 KST)</b>이라 발송이 막혀 있습니다. 정보통신망법상 야간 광고성 정보는 별도의 야간 수신동의가 필요한데,
        받지 않기로 했습니다. 아침 8시 이후에 보내주세요.
      </div>` : ''}
      <div class="card">
        <h3>새 캠페인</h3>
        <form method="POST" action="/tc-backstage/campaigns" style="display:grid;gap:10px;max-width:620px">
          <div>
            <label>템플릿에서 불러오기</label>
            <div style="display:flex;gap:8px;align-items:center;flex-wrap:wrap">
              <select id="tplPick" style="padding:9px 12px;border:1px solid var(--line);border-radius:9px;min-width:220px">
                <option value="">직접 입력</option>
                ${templates.map((t) => `<option value="${t.id}">${escapeHtml(t.name)}</option>`).join('')}
              </select>
              <a class="btn btn-secondary" href="/tc-backstage/campaigns/templates" style="font-size:13px">템플릿 관리</a>
            </div>
            <div style="font-size:12px;color:var(--muted);margin-top:4px">
              고르면 아래 제목·내용이 채워집니다. 템플릿은 문구만 담습니다 — 보상과 대상은 매번 직접 정하세요.
            </div>
          </div>
          <div>
            <label>제목</label>
            <input type="text" name="title" id="campTitle" required maxlength="200" placeholder="(광고) 주말 이벤트 안내"
              style="width:100%;padding:9px 12px;border:1px solid var(--line);border-radius:9px">
            <div style="font-size:12px;color:var(--muted);margin-top:4px">
              <b>(광고)</b> 로 시작해야 저장됩니다 — 정보통신망법 §50 ④.
            </div>
          </div>
          <div>
            <label>내용</label>
            <textarea name="body" id="campBody" required rows="3" placeholder="{nickname}님, 지금 눌러서 들어오면 50골드!"
              style="width:100%;padding:9px 12px;border:1px solid var(--line);border-radius:9px"></textarea>
            <div style="font-size:12px;color:var(--muted);margin-top:4px;line-height:1.6">
              발송할 때 아래 한 줄이 본문 끝에 자동으로 붙습니다 — 직접 쓰지 마세요.<br>
              <span class="mono" style="color:#5A4038">${escapeHtml(MARKETING_OPT_OUT_LINE.trim())}</span>
            </div>
          </div>
          <div>
            <label>받는 사람 값 끼워 넣기</label>
            <div style="font-size:12.5px;color:var(--muted);line-height:1.7">
              ${PUSH_TEMPLATE_VARS.map((v) => `<span class="mono" style="color:#5A4038">{${v.name}}</span>
                — ${escapeHtml(v.label)}(${escapeHtml(v.help)})`).join('<br>')}<br>
              제목과 내용 양쪽에 쓸 수 있습니다. 적어둔 변수 이름이 틀리면 저장되지 않습니다 —
              중괄호째로 발송되는 사고를 막기 위해서입니다.
            </div>
          </div>
          <div>
            <label>미리보기</label>
            <div id="campPreview" style="border:1px dashed var(--line);border-radius:9px;padding:11px 13px;
                 background:var(--surface-strong);font-size:13.5px;line-height:1.6;white-space:pre-wrap;color:var(--muted)">
              제목과 내용을 입력하면 여기에 보입니다.
            </div>
            <div style="font-size:12px;color:var(--muted);margin-top:4px">
              닉네임 자리에는 예시 <b>${escapeHtml(PUSH_TEMPLATE_VARS[0].sample)}</b> 이 들어갑니다. 수신거부 안내도 붙은 상태입니다.
            </div>
          </div>
          <div style="display:flex;gap:10px;flex-wrap:wrap">
            <div>
              <label>골드 보상</label>
              <input type="number" name="reward_gold" value="0" min="0" step="10"
                style="width:130px;padding:9px 12px;border:1px solid var(--line);border-radius:9px">
            </div>
            <div>
              <label>또는 아이템</label>
              <select name="reward_item_key" style="padding:9px 12px;border:1px solid var(--line);border-radius:9px">
                <option value="">없음</option>
                ${items.map((i) => `<option value="${escapeHtml(i.item_key)}">${escapeHtml(i.name_ko)}</option>`).join('')}
              </select>
            </div>
            <div>
              <label>아이템 기간(일)</label>
              <input type="number" name="reward_days" min="1" placeholder="비우면 영구/상품 기본값"
                style="width:170px;padding:9px 12px;border:1px solid var(--line);border-radius:9px">
              <div style="font-size:12px;color:var(--muted);margin-top:4px">
                영구 아이템에 일수를 넣으면 <b>그 기간만 쓰는 체험</b>으로 나갑니다. 비우면 영구.
                이미 영구로 가진 사람에게는 아무 일도 일어나지 않습니다(뺏지 않음).
              </div>
            </div>
          </div>
          <div>
            <label>수령 마감 (KST)</label>
            <input type="datetime-local" name="claim_deadline"
              style="padding:9px 12px;border:1px solid var(--line);border-radius:9px">
            <div style="font-size:12px;color:var(--muted);margin-top:4px">
              비우면 계속 받을 수 있습니다. 마감 후에 눌러도 앱은 열리지만 보상은 나가지 않습니다.
            </div>
          </div>
          <div>
            <label>대상</label>
            <select name="target_filter" style="padding:9px 12px;border:1px solid var(--line);border-radius:9px">
              <option value="all">전체</option>
              <option value="android">안드로이드</option>
              <option value="ios">iOS</option>
            </select>
          </div>
          <div>
            <label>예약 발송 (KST)</label>
            <input type="datetime-local" name="scheduled_at"
              style="padding:9px 12px;border:1px solid var(--line);border-radius:9px">
            <div style="font-size:12px;color:var(--muted);margin-top:4px;line-height:1.6">
              비우면 저장만 하고, 아래 목록에서 손으로 눌러 보냅니다. 채우면 그 시각이 지난 뒤
              <b>1분 안</b>에 자동으로 나갑니다.<br>
              <b>21~08시(KST)는 입력할 수 없습니다</b> — 야간 광고성 푸시는 별도 동의가 필요해서
              받지 않기로 했고, 저장을 막지 않으면 그 시각에 조용히 실패하는 예약이 생깁니다.
            </div>
          </div>
          <div><button class="btn btn-primary">저장</button></div>
        </form>
        <script>
        (function(){
          // 템플릿 원문과 치환 규칙을 서버와 같은 값으로 들고 있는다. 미리보기가
          // 실제 발송과 다르면 미리보기를 믿지 않게 되고, 그러면 없는 것과 같다.
          var TPL = ${JSON.stringify(templates.map((t) => ({ id: String(t.id), title: t.title, body: t.body }))).replace(/</g, '\\u003c')};
          var SAMPLE = ${JSON.stringify(PUSH_TEMPLATE_VARS[0].sample).replace(/</g, '\\u003c')};
          var OPT_OUT = ${JSON.stringify(MARKETING_OPT_OUT_LINE).replace(/</g, '\\u003c')};
          var pick = document.getElementById('tplPick');
          var title = document.getElementById('campTitle');
          var body = document.getElementById('campBody');
          var out = document.getElementById('campPreview');
          // 닉네임 자리를 집는 정규식. 서버(push_template.js)가 만들어 준
          // 소스를 그대로 쓴다 — 미리보기가 실제 발송과 다르면 미리보기를
          // 믿지 않게 되고, 그러면 없는 것과 같다.
          var NICK_RE = new RegExp(${JSON.stringify(NICKNAME_PREVIEW_RE_SOURCE)}, 'g');
          function render(s){ return String(s||'').replace(NICK_RE, SAMPLE); }
          function draw(){
            var t = render(title.value).trim();
            var b = render(body.value);
            if (!t && !b.trim()) {
              out.textContent = '제목과 내용을 입력하면 여기에 보입니다.';
              out.style.color = 'var(--muted)';
              return;
            }
            // 수신거부 안내는 발송할 때 붙으므로 미리보기에도 붙인다. 이미
            // 적어둔 사람에게 두 번 붙지 않게 하는 판정도 서버와 같다.
            if (b.indexOf('수신거부') === -1) b = b.replace(/\\s+$/, '') + OPT_OUT;
            out.textContent = (t ? t + '\\n' : '') + b;
            out.style.color = 'var(--text)';
          }
          pick.addEventListener('change', function(){
            if (!pick.value) return;
            for (var i = 0; i < TPL.length; i++) {
              if (TPL[i].id === pick.value) { title.value = TPL[i].title; body.value = TPL[i].body; break; }
            }
            draw();
          });
          title.addEventListener('input', draw);
          body.addEventListener('input', draw);
          draw();
        })();
        </script>
      </div>
      <div class="card">
        <h3>캠페인 <span style="font-size:13px;color:#888;font-weight:400">${campaigns.length}개</span></h3>
        ${campaigns.length ? `<div class="table-wrap"><table>
          <tr><th>발송일</th><th>내용</th><th>보상</th><th>상태</th>
              <th style="text-align:right">발송</th><th style="text-align:right">열람</th>
              <th style="text-align:right">수령</th><th></th></tr>
          ${rows}
        </table></div>` : '<div class="empty">아직 캠페인이 없습니다</div>'}
      </div>
    `;
    return html(res, layout('마케팅 푸시', content, 'campaigns'));
  }

  if (pathname === '/tc-backstage/campaigns' && method === 'POST') {
    const body = await parseBody(req);
    const title = (body.title || '').trim();
    const text = (body.body || '').trim();
    if (!title || !text) {
      return redirect(res, '/tc-backstage/campaigns?r=fail&msg='
        + encodeURIComponent('제목과 내용을 모두 입력해 주세요.'));
    }
    // 정보통신망법 §50 ④ — 광고성 정보는 제목 맨 앞에 "(광고)". A hint under
    // the field was not enough: this is a per-campaign rule that has to hold
    // every time, and the person typing at 2am is the one who forgets. Both
    // bracket shapes because a Korean IME produces （광고） as readily as
    // (광고).
    // Gold wins over an item in claimPushCampaign, so a campaign carrying both
    // silently pays only the gold. Nothing errors, and the item quietly never
    // reaches anyone — refuse it here instead of discovering it after a send.
    if ((parseInt(body.reward_gold, 10) || 0) > 0 && body.reward_item_key) {
      return redirect(res, '/tc-backstage/campaigns?r=fail&msg='
        + encodeURIComponent('골드와 아이템 중 하나만 지정해 주세요. 둘 다 넣으면 골드만 지급됩니다.'));
    }
    if (!adTitleLooksLabelled(title)) {
      return redirect(res, '/tc-backstage/campaigns?r=fail&msg='
        + encodeURIComponent('광고성 정보라서 제목이 "(광고)" 로 시작해야 합니다. 정보통신망법 §50 ④.'));
    }
    // 오타난 변수는 저장에서 막는다. 렌더는 모르는 변수를 그냥 통과시키므로,
    // {nickanme} 는 중괄호째로 수천 명에게 나간 뒤에야 드러난다.
    const varError = templateTextError(title) || templateTextError(text);
    if (varError) {
      return redirect(res, '/tc-backstage/campaigns?r=fail&msg=' + encodeURIComponent(varError));
    }
    // 예약 시각. 입력은 KST 벽시계이고, 변환은 이 프로세스의 타임존에
    // 의존하지 않도록 여기서 한다.
    const scheduledAt = parseKstDateTimeInput(body.scheduled_at);
    if (body.scheduled_at && !scheduledAt) {
      return redirect(res, '/tc-backstage/campaigns?r=fail&msg='
        + encodeURIComponent('예약 시각을 읽을 수 없습니다. 날짜와 시간을 다시 골라 주세요.'));
    }
    if (scheduledAt) {
      // 지난 시각으로 예약하면 다음 틱에서 바로 나간다. 그게 의도일 수도
      // 있지만 보통은 날짜를 잘못 고른 것이고, 광고 푸시는 "어 왜 벌써
      // 나갔지"를 되돌릴 방법이 없다.
      if (new Date(scheduledAt).getTime() <= Date.now()) {
        return redirect(res, '/tc-backstage/campaigns?r=fail&msg='
          + encodeURIComponent('예약 시각이 이미 지났습니다. 지금 보내려면 예약을 비우고 저장한 뒤 발송을 누르세요.'));
      }
      // 야간 예약은 저장 자체를 막는다. 받아두면 그 시각에 조용히 실패하고,
      // 실패를 알아차리는 건 아침에 목록을 볼 때다.
      if (isKstNight(new Date(scheduledAt))) {
        return redirect(res, '/tc-backstage/campaigns?r=fail&msg='
          + encodeURIComponent('21~08시(KST)에는 광고성 푸시를 보내지 않습니다. 08~21시 사이로 예약해 주세요.'));
      }
    }
    await createPushCampaign({
      title,
      body: text,
      rewardGold: body.reward_gold,
      rewardItemKey: body.reward_item_key || null,
      rewardDays: body.reward_days || null,
      // The field is KST wall-clock by contract, converted here so it does not
      // depend on the timezone this process happens to run in.
      claimDeadline: parseKstDateTimeInput(body.claim_deadline),
      targetFilter: body.target_filter || 'all',
      scheduledAt,
    }, sessionInfo.session.username || 'admin');
    return redirect(res, '/tc-backstage/campaigns?msg=' + encodeURIComponent(
      scheduledAt
        ? `예약했습니다. ${formatDate(scheduledAt)} 에 자동으로 나갑니다.`
        : '저장했습니다.'));
  }

  const campaignUnscheduleMatch = pathname.match(/^\/tc-backstage\/campaigns\/(\d+)\/unschedule$/);
  if (campaignUnscheduleMatch && method === 'POST') {
    const done = await cancelCampaignSchedule(parseInt(campaignUnscheduleMatch[1], 10));
    return done.success
      ? redirect(res, '/tc-backstage/campaigns?msg='
        + encodeURIComponent('예약을 취소했습니다. 캠페인은 작성 중으로 남아 있습니다.'))
      // 예약이 아니었다는 건 보통 그 사이에 발송 시각이 지나 이미 나갔다는
      // 뜻이다. "취소했습니다"로 답하면 안 나간 줄로 알게 된다.
      : redirect(res, '/tc-backstage/campaigns?r=fail&msg='
        + encodeURIComponent('취소하지 못했습니다. 그 사이에 발송됐는지 목록에서 확인해 주세요.'));
  }

  // ── 푸시 문구 템플릿 ─────────────────────────────────────────────────
  //
  // 문구만 담는다. 보상·대상·마감을 같이 넣으면 "문구만 가져오려다 골드 500 도
  // 따라온" 사고가 나는데, 그건 발송 뒤에야 드러난다. 저장되는 문구는 치환 전
  // 원문이라 {nickname} 이 그대로 남아 있고, 치환은 발송 순간에 1인분씩 된다.
  if (pathname === '/tc-backstage/campaigns/templates' && method === 'GET') {
    const templates = await listPushTemplates();
    const notice = url.searchParams.get('msg');
    const failed = url.searchParams.get('r') === 'fail';
    const editId = parseInt(url.searchParams.get('edit'), 10) || 0;
    const editing = editId ? templates.find((t) => t.id === editId) : null;

    const field = (label, inner, hint = '') => `<div>
      <label>${label}</label>${inner}
      ${hint ? `<div style="font-size:12px;color:var(--muted);margin-top:4px;line-height:1.6">${hint}</div>` : ''}
    </div>`;
    const INPUT = 'width:100%;padding:9px 12px;border:1px solid var(--line);border-radius:9px';

    const rows = templates.map((t) => `<tr>
      <td style="font-weight:700">${escapeHtml(t.name)}</td>
      <td>
        <div style="font-weight:700">${escapeHtml(t.title)}</div>
        <div style="font-size:12px;color:#777;white-space:pre-wrap">${escapeHtml(t.body)}</div>
      </td>
      <td style="font-size:12px;color:#888;white-space:nowrap">
        ${templateVarsUsed(`${t.title} ${t.body}`).map((v) => `<span class="mono">{${v}}</span>`).join(' ') || '<span style="color:#bbb">없음</span>'}
      </td>
      <td style="font-size:12px;color:#888;white-space:nowrap">${formatDate(t.updated_at)}</td>
      <td style="white-space:nowrap">
        <a class="btn btn-secondary" style="font-size:12px;padding:5px 10px"
           href="/tc-backstage/campaigns/templates?edit=${t.id}">수정</a>
        <form method="POST" action="/tc-backstage/campaigns/templates/${t.id}/delete" style="display:inline"
              onsubmit="return confirm('${jsEscape(t.name)}\\n\\n템플릿을 지웁니다. 이미 만들어 둔 캠페인의 문구는 그대로 남습니다.')">
          <button class="btn btn-danger" style="font-size:12px;padding:5px 10px">삭제</button>
        </form>
      </td>
    </tr>`).join('');

    const content = `
      ${pageHeader('푸시 템플릿',
        '마케팅 푸시에서 불러 쓰는 문구입니다. 자주 쓰는 안내를 한 번 적어두고 캠페인마다 불러옵니다.'
        + '<br>문구만 담습니다 — 보상·대상·수령 마감은 캠페인을 만들 때마다 직접 정합니다.')}
      ${notice ? `<div class="card" style="border-left:4px solid ${failed ? '#c62828' : '#2e7d32'};color:${failed ? '#c62828' : '#2e7d32'};font-weight:700">${escapeHtml(notice)}</div>` : ''}
      <div class="card"><a class="btn btn-secondary" href="/tc-backstage/campaigns">← 마케팅 푸시로</a></div>
      <div class="card">
        <h3>${editing ? `템플릿 수정 · ${escapeHtml(editing.name)}` : '새 템플릿'}</h3>
        <form method="POST" action="/tc-backstage/campaigns/templates${editing ? `/${editing.id}` : ''}"
              style="display:grid;gap:10px;max-width:620px">
          ${field('이름', `<input type="text" name="name" required maxlength="80"
            value="${editing ? escapeHtml(editing.name) : ''}"
            placeholder="주말 이벤트 안내" style="${INPUT}">`,
            '목록과 캠페인 드롭다운에 보이는 이름입니다. 겹치면 저장되지 않습니다.')}
          ${field('제목', `<input type="text" name="title" required maxlength="200"
            value="${editing ? escapeHtml(editing.title) : ''}"
            placeholder="(광고) {nickname}님, 주말 이벤트 열렸어요" style="${INPUT}">`,
            '<b>(광고)</b> 로 시작해야 저장됩니다 — 정보통신망법 §50 ④. 캠페인에서도 같은 검사를 한 번 더 합니다.')}
          ${field('내용', `<textarea name="body" required rows="3"
            placeholder="지금 눌러서 들어오면 50골드!" style="${INPUT}">${editing ? escapeHtml(editing.body) : ''}</textarea>`,
            '수신거부 안내는 발송할 때 자동으로 붙습니다 — 여기 쓰지 마세요.<br>'
            + `<span class="mono" style="color:#5A4038">${escapeHtml(MARKETING_OPT_OUT_LINE.trim())}</span>`)}
          ${field('쓸 수 있는 변수',
            `<div style="font-size:12.5px;color:var(--muted);line-height:1.7">
              ${PUSH_TEMPLATE_VARS.map((v) => `<span class="mono" style="color:#5A4038">{${v.name}}</span>
                — ${escapeHtml(v.label)}(${escapeHtml(v.help)})`).join('<br>')}
            </div>`,
            '이름이 틀린 변수는 저장되지 않습니다. 렌더는 모르는 변수를 그냥 통과시키므로, 막지 않으면 중괄호째로 발송됩니다.')}
          <div style="display:flex;gap:8px;align-items:center">
            <button class="btn btn-primary">${editing ? '수정' : '저장'}</button>
            ${editing ? '<a class="btn btn-secondary" href="/tc-backstage/campaigns/templates">취소</a>' : ''}
          </div>
        </form>
      </div>
      <div class="card">
        <h3>템플릿 <span style="font-size:13px;color:#888;font-weight:400">${templates.length}개</span></h3>
        ${templates.length ? `<div class="table-wrap"><table>
          <tr><th>이름</th><th>문구</th><th>변수</th><th>수정</th><th></th></tr>${rows}
        </table></div>` : '<div class="empty">아직 템플릿이 없습니다</div>'}
      </div>
    `;
    return html(res, layout('푸시 템플릿', content, 'campaign-templates'));
  }

  const templateSaveMatch = pathname.match(/^\/tc-backstage\/campaigns\/templates(?:\/(\d+))?$/);
  if (templateSaveMatch && method === 'POST') {
    const id = templateSaveMatch[1] ? parseInt(templateSaveMatch[1], 10) : 0;
    const body = await parseBody(req);
    const name = (body.name || '').trim();
    const title = (body.title || '').trim();
    const text = (body.body || '').trim();
    const back = (msg, ok = false) => redirect(res,
      `/tc-backstage/campaigns/templates${id && !ok ? `?edit=${id}&` : '?'}`
      + (ok ? '' : 'r=fail&') + 'msg=' + encodeURIComponent(msg));

    if (!name || !title || !text) return back('이름·제목·내용을 모두 입력해 주세요.');
    // 캠페인 쪽에서도 검사하지만 여기서도 막는다. 템플릿은 "그대로 불러
    // 보내는" 용도라서, 통과시켜 두면 (광고) 없는 제목이 캠페인 폼을 거쳐
    // 그대로 나가기를 기다리고 앉아 있는다.
    if (!adTitleLooksLabelled(title)) {
      return back('광고성 정보라서 제목이 "(광고)" 로 시작해야 합니다. 정보통신망법 §50 ④.');
    }
    const varError = templateTextError(title) || templateTextError(text);
    if (varError) return back(varError);

    const saved = id
      ? await updatePushTemplate(id, { name, title, body: text })
      : await createPushTemplate({ name, title, body: text },
        sessionInfo.session.username || 'admin');
    if (!saved.success) {
      return back(saved.message || '저장하지 못했습니다. 템플릿이 그 사이에 지워졌는지 확인해 주세요.');
    }
    return back(id ? '수정했습니다.' : '저장했습니다.', true);
  }

  const templateDeleteMatch = pathname.match(/^\/tc-backstage\/campaigns\/templates\/(\d+)\/delete$/);
  if (templateDeleteMatch && method === 'POST') {
    await deletePushTemplate(parseInt(templateDeleteMatch[1], 10));
    // 캠페인은 저장할 때 문구를 자기 행에 복사해 들고 간다. 그래서 템플릿을
    // 지워도 이미 만들어 둔 캠페인이나 발송된 기록은 멀쩡하다.
    return redirect(res, '/tc-backstage/campaigns/templates?msg='
      + encodeURIComponent('템플릿을 지웠습니다. 이미 만들어 둔 캠페인의 문구는 그대로입니다.'));
  }

  if (pathname === '/tc-backstage/campaigns/probe-tokens' && method === 'POST') {
    const rows = await getAllFcmTokenRows();
    if (rows.length === 0) {
      return redirect(res, '/tc-backstage/campaigns?r=fail&msg='
        + encodeURIComponent('검사할 토큰이 없습니다.'));
    }
    const probe = await probeFcmTokens(rows);
    const marked = await markFcmTokensInvalid(probe.dead.map((r) => r.id));
    const msg = probe.error
      ? `검사하지 못했습니다: ${probe.error}`
      : `${formatNumber(probe.checked)}개 검사, ${formatNumber(marked)}개가 앱을 지운 것으로 확인됐습니다.`
        + (probe.errors ? ` (판정 불가 ${formatNumber(probe.errors)}개 — 다음 검사 때 다시 봅니다)` : '');
    return redirect(res, '/tc-backstage/campaigns?r='
      + (probe.error ? 'fail' : 'ok') + '&msg=' + encodeURIComponent(msg));
  }

  const campaignSendMatch = pathname.match(/^\/tc-backstage\/campaigns\/(\d+)\/send$/);
  if (campaignSendMatch && method === 'POST') {
    const id = parseInt(campaignSendMatch[1], 10);
    const camp = await getPushCampaign(id);
    if (!camp) {
      return redirect(res, '/tc-backstage/campaigns?r=fail&msg='
        + encodeURIComponent('캠페인을 찾을 수 없습니다.'));
    }
    // 절차는 push_campaign_send.js 에 있다 — 예약 발송 틱과 같은 코드여야
    // 야간 금지나 수신자 선기록이 한쪽에만 적용되는 일이 없다.
    const result = await sendCampaign(camp, {
      getMarketingAudience, reserveCampaignRecipients, sendBroadcastPush,
      markFcmTokensInvalid, openCampaignForClaims, recordCampaignSend, isKstNight,
      claimCampaignForSend, failCampaignSend,
    });
    if (!result.sent) {
      return redirect(res, '/tc-backstage/campaigns?r=fail&msg='
        + encodeURIComponent(result.message));
    }
    return redirect(res, '/tc-backstage/campaigns?r='
      + (result.problem ? 'fail' : 'ok') + '&msg=' + encodeURIComponent(
      `${formatNumber(result.successCount)}명에게 보냈습니다.`
      + (result.failCount ? ` (실패 ${formatNumber(result.failCount)})` : '')
      + result.problem));
  }

  const campaignDetailMatch = pathname.match(/^\/tc-backstage\/campaigns\/(\d+)$/);
  if (campaignDetailMatch && method === 'GET') {
    const id = parseInt(campaignDetailMatch[1], 10);
    const camp = await getPushCampaign(id);
    if (!camp) return html(res, layout('찾을 수 없음', '<div class="empty">캠페인을 찾을 수 없습니다</div>', 'campaigns'), 404);
    const page = Math.max(1, parseInt(url.searchParams.get('page'), 10) || 1);
    const offset = (page - 1) * PAGE_ROWS;
    const list = await getCampaignRecipients(id, PAGE_ROWS, offset);
    const rows = list.rows.map((r) => `<tr>
      <td><a href="/tc-backstage/users/${encodeURIComponent(r.nickname)}" style="font-weight:700">${escapeHtml(r.nickname)}</a></td>
      <td>${r.status === 'sent'
        ? '<span class="badge" style="background:#e8f5e9;color:#2e7d32">발송</span>'
        : '<span class="badge" style="background:#ffebee;color:#c62828">실패</span>'}</td>
      <td style="font-size:12px;color:#888">${r.opened_at ? formatDate(r.opened_at) : '-'}</td>
      <td style="font-size:12px;color:#888">${r.claimed_at ? formatDate(r.claimed_at) : '-'}</td>
    </tr>`).join('');
    return html(res, layout(`캠페인 · ${escapeHtml(camp.title)}`, `
      ${pageHeader(escapeHtml(camp.title),
        '눌러서 들어온 시각과 보상을 받은 시각입니다. 마감이 지난 뒤에 누른 사람은 열람만 남고 수령은 비어 있습니다.')}
      <div class="card"><a class="btn" href="/tc-backstage/campaigns">← 목록으로</a></div>
      <div class="card">
        <h3>${pageRangeLabel(page, offset, list.rows.length)}</h3>
        ${list.rows.length ? `<div class="table-wrap"><table>
          <tr><th>유저</th><th>발송</th><th>열람</th><th>수령</th></tr>${rows}
        </table></div>` : '<div class="empty">수신자가 없습니다</div>'}
        ${pagerLinks(`/tc-backstage/campaigns/${id}`, page, list.hasMore)}
      </div>
    `, 'campaigns'));
  }

  if (pathname === '/tc-backstage/shop/history' && method === 'GET') {
    const page = Math.max(1, parseInt(url.searchParams.get('page'), 10) || 1);
    const itemKey = url.searchParams.get('item') || '';
    const who = (url.searchParams.get('who') || '').trim();
    const filters = { itemKey: itemKey || null, nickname: who || null };
    const [log, sum, items] = await Promise.all([
      getShopPurchaseLog({ ...filters, limit: PAGE_ROWS, offset: (page - 1) * PAGE_ROWS }),
      getShopPurchaseLogSummary(filters),
      getAllShopItemsAdmin(),
    ]);
    const offset = (page - 1) * PAGE_ROWS;
    // Filters live in the query string, so paging has to carry them along.
    const qs = (p) => {
      const q = new URLSearchParams();
      if (itemKey) q.set('item', itemKey);
      if (who) q.set('who', who);
      if (p > 1) q.set('page', String(p));
      const t = q.toString();
      return t ? `?${t}` : '';
    };
    const CATEGORY_TINTS = {
      banner: '#e3f2fd;color:#1565c0',
      title: '#fff3e0;color:#e65100',
      theme: '#e8eaf6;color:#283593',
      utility: '#fce4ec;color:#880e4f',
      feature: '#ede7f6;color:#5e35b1',
      card_skin: '#f1f8e9;color:#33691e',
    };
    const rowsHtml = log.rows.map((r) => `<tr>
      <td style="font-size:12px;color:#888;white-space:nowrap">${formatDate(r.at)}</td>
      <td><a href="/tc-backstage/users/${encodeURIComponent(r.nickname)}" style="font-weight:700">${escapeHtml(r.nickname)}</a></td>
      <td>
        <div style="font-weight:600">${escapeHtml(r.itemName || r.itemKey || '-')}</div>
        ${r.itemKey ? `<div class="muted mono" style="font-size:11px">${escapeHtml(r.itemKey)}</div>` : ''}
      </td>
      <td>${r.category ? `<span class="badge" style="background:${CATEGORY_TINTS[r.category] || '#f5f5f5;color:#333'}">${escapeHtml(r.category)}</span>` : '<span style="color:#bbb">-</span>'}</td>
      <td>${r.kind === 'extend'
        ? '<span class="badge" style="background:#fff8e1;color:#8d6e00">연장</span>'
        : '<span class="badge" style="background:#e8f5e9;color:#2e7d32">신규</span>'}</td>
      <td style="font-size:12px">${r.isPermanent ? '영구' : (r.durationDays ? `${r.durationDays}일` : '-')}</td>
      <td style="text-align:right;font-weight:700;color:#d07a16">${formatNumber(r.price)}</td>
    </tr>`).join('');

    const content = `
      ${pageHeader('상점 구매',
        '골드로 산 기록입니다. 처음 산 것과 <b>기간을 늘린 것</b>을 함께 봅니다 — 재구매는 새 행이 아니라 만료일 갱신이라, 아이템 목록만 보면 통째로 빠집니다.'
        + '<br>현금 결제는 <a href="/tc-backstage/iap-receipts">결제내역</a>에 있습니다.')}
      ${summaryStrip([
        { label: '구매 건수', value: formatNumber(sum.purchases), meta: `그중 연장 ${formatNumber(sum.extends)}건` },
        { label: '사용된 골드', value: formatNumber(sum.spent), valueColor: '#d07a16' },
        { label: '구매자', value: formatNumber(sum.buyers), meta: '중복 제외' },
        { label: '마지막 구매', value: sum.lastAt ? formatDate(sum.lastAt) : '-' },
      ])}
      <div class="card">
        <form method="GET" action="/tc-backstage/shop/history"
              style="display:flex;gap:10px;flex-wrap:wrap;align-items:center">
          <select name="item" style="padding:9px 12px;border:1px solid var(--line);border-radius:9px;font-size:14px">
            <option value="">아이템 전체</option>
            ${items.map((i) => `<option value="${escapeHtml(i.item_key)}"${i.item_key === itemKey ? ' selected' : ''}>${escapeHtml(i.name_ko)}</option>`).join('')}
          </select>
          <input type="text" name="who" value="${escapeHtml(who)}" placeholder="닉네임 (일부만 입력해도 됩니다)"
                 style="flex:1;min-width:200px;padding:9px 12px;border:1px solid var(--line);border-radius:9px;font-size:14px">
          <button class="btn btn-primary">찾기</button>
          ${itemKey || who ? '<a class="btn btn-secondary" href="/tc-backstage/shop/history">전체 보기</a>' : ''}
        </form>
      </div>
      <div class="card">
        <h3>${pageRangeLabel(page, offset, log.rows.length)}</h3>
        ${log.rows.length ? `<div class="table-wrap"><table>
          <tr><th>일시</th><th>유저</th><th>아이템</th><th>분류</th><th>구분</th><th>기간</th><th style="text-align:right">골드</th></tr>
          ${rowsHtml}
        </table></div>` : '<div class="empty">조건에 맞는 구매가 없습니다</div>'}
        <div style="display:flex;gap:8px;align-items:center;margin-top:14px">
          ${page > 1
            ? `<a class="btn" href="/tc-backstage/shop/history${qs(page - 1)}">← 이전</a>`
            : '<span class="btn" style="opacity:.4;pointer-events:none">← 이전</span>'}
          ${log.hasMore
            ? `<a class="btn" href="/tc-backstage/shop/history${qs(page + 1)}">다음 →</a>`
            : '<span class="btn" style="opacity:.4;pointer-events:none">다음 →</span>'}
        </div>
      </div>
    `;
    return html(res, layout('상점 구매', content, 'shop-history'));
  }

  if (pathname === '/tc-backstage/shop' && method === 'GET') {
    const [items, holders] = await Promise.all([
      getAllShopItemsAdmin(),
      getShopItemHolderCounts(),
    ]);
    const now = new Date();

    /// "쓰고 있는 사람" for one item.
    ///
    /// Live holders first, since that is the question — an item with 200 sales
    /// and 3 live holders is a different item from one with 200 of each. The
    /// worn count only appears for things you equip; for a pass, holding it IS
    /// using it. The lapsed count only appears when there are any, so the cell
    /// stays quiet for items that have never expired on anyone.
    function holderCell(item) {
      if (item.effect_type === 'profile_photo') {
        // Both tiers extend one expiry on tc_users, so the number belongs to
        // the capability. Shown on each tier with a note rather than split
        // between them, which would be a made-up split.
        return `<div style="font-weight:700">${formatNumber(holders.profilePhotoActive)}</div>
          <div style="font-size:11px;color:#999">7일·30일 합계</div>`;
      }
      const h = holders.byKey[item.item_key];
      if (!h || h.total === 0) return '<span style="color:#bbb">-</span>';
      const lapsed = h.total - h.active;
      const equippable = ['banner', 'title', 'theme', 'card_skin'].includes(item.category);
      return `<div style="font-weight:700;color:${h.active > 0 ? '#2e7d32' : '#bbb'}">${formatNumber(h.active)}</div>
        <div style="font-size:11px;color:#999">
          ${equippable ? `착용 ${formatNumber(h.equipped)}` : ''}${equippable && lapsed > 0 ? ' · ' : ''}${lapsed > 0 ? `만료 ${formatNumber(lapsed)}` : ''}
        </div>`;
    }

    function saleWindow(item) {
      if (!item.sale_start && !item.sale_end) return '';
      const start = item.sale_start ? new Date(item.sale_start) : null;
      const end = item.sale_end ? new Date(item.sale_end) : null;
      if (start && start > now) return '<span class="badge" style="background:#e3f2fd;color:#1565c0">예정</span>';
      if (end && end < now) return '<span class="badge" style="background:#f3e5f5;color:#6a1b9a">기간 종료</span>';
      return '<span class="badge" style="background:#e8f5e9;color:#2e7d32">기간 중</span>';
    }

    function newBadge(item) {
      if (!item.new_until) return '';
      const until = new Date(item.new_until);
      if (until < now) return '';
      return ' <span class="badge" style="background:#ffebee;color:#d32f2f">NEW</span>';
    }

    // The everyday question about an item is "is it on sale", so that is the
    // one thing this page lets you change — one button, no form fields, no way
    // to reshape the item by accident.
    function saleButton(item) {
      const on = item.is_purchasable;
      return `<form method="POST" action="/tc-backstage/shop/${item.id}/toggle-sale" style="display:inline">
        <button type="submit" class="btn ${on ? 'btn-secondary' : 'btn-primary'}"
          style="font-size:12px;padding:5px 12px;${on ? 'color:#2e7d32;border-color:#bfe0c5' : ''}">
          ${on ? '판매 중 · 끄기' : '판매 꺼짐 · 켜기'}
        </button>
      </form>`;
    }

    const GROUPS = [
      { key: 'feature', label: '이용권', hint: '프로필 사진·비공개·커스텀 칭호. 효과 유형이 곧 기능이라 구조를 건드리면 앱에서 사라집니다.' },
      { key: 'utility', label: '유틸', hint: '카운터, 닉네임 변경, 전적 초기화 등' },
      { key: 'banner', label: '배너', hint: '' },
      { key: 'title', label: '칭호', hint: '' },
      { key: 'theme', label: '테마', hint: '' },
      { key: 'card_skin', label: '카드 스킨', hint: '' },
    ];
    const seen = new Set(GROUPS.map((g) => g.key));
    for (const item of items) {
      if (item.category && !seen.has(item.category)) {
        seen.add(item.category);
        GROUPS.push({ key: item.category, label: item.category, hint: '' });
      }
    }

    const row = (item) => `<tr data-search="${escapeHtml(((item.item_key || '') + ' ' + (item.name_ko || '') + ' ' + (item.effect_type || '')).toLowerCase())}">
      <td>
        <div style="font-weight:600">${escapeHtml(item.name_ko)}</div>
        <div style="font-family:monospace;font-size:11px;color:#999">${escapeHtml(item.item_key)}</div>
      </td>
      <td style="font-size:12px">${item.effect_type
        ? `<span class="badge" style="background:#ede7f6;color:#5e35b1">${escapeHtml(item.effect_type)}</span>`
        : '<span style="color:#bbb">-</span>'}</td>
      <td style="text-align:right;font-weight:600;color:#d07a16">${formatNumber(item.price || 0)}</td>
      <td style="font-size:12px">${item.is_permanent ? '영구' : (item.duration_days ? item.duration_days + '일' : '-')}</td>
      <td style="font-size:12px">${saleWindow(item)}${item.is_season ? ' <span class="badge" style="background:#fff8e1;color:#8d6e00">시즌</span>' : ''}${newBadge(item)}</td>
      <td style="text-align:right;font-size:12px">${holderCell(item)}</td>
      <td>${saleButton(item)}</td>
      <td><a href="/tc-backstage/shop/${item.id}" class="btn btn-secondary" style="font-size:12px;padding:5px 12px">수정</a></td>
    </tr>`;

    const groupHtml = GROUPS.map((g) => {
      const rows = items.filter((i) => (i.category || '') === g.key);
      if (rows.length === 0) return '';
      const onSale = rows.filter((i) => i.is_purchasable).length;
      return `<div class="card">
        <h3 style="margin-bottom:2px">${escapeHtml(g.label)}
          <span style="font-weight:400;color:#888;font-size:13px">${rows.length}개 · 판매 중 ${onSale}개</span>
        </h3>
        ${g.hint ? `<div style="font-size:12px;color:#999;margin-bottom:10px">${escapeHtml(g.hint)}</div>` : '<div style="height:8px"></div>'}
        <div class="table-wrap"><table>
          <tr><th>아이템</th><th>효과</th><th style="text-align:right">가격</th><th>기간</th><th>판매기간</th><th style="text-align:right">쓰는 중</th><th>판매</th><th></th></tr>
          ${rows.map(row).join('')}
        </table></div>
      </div>`;
    }).join('');

    const purchasableItems = items.filter((item) => item.is_purchasable).length;
    const seasonalItems = items.filter((item) => item.is_season).length;
    const featureItems = items.filter((item) => item.category === 'feature').length;

    const content = `
      ${pageHeader(
        '상점 아이템',
        '판매 여부는 목록에서 바로 켜고 끌 수 있습니다. 분류·효과 같은 구조는 수정 화면에서 잠금을 풀어야 바뀝니다.'
        + '<br><b>쓰는 중</b>은 지금 기간이 남아 있는 보유자 수입니다. 배너·칭호처럼 장착하는 것은 그중 실제로 착용한 수를, 만료된 보유자가 있으면 그 수를 아래에 같이 적습니다.',
        `<a href="/tc-backstage/shop/add" class="btn btn-primary">+ 아이템 추가</a>`
      )}
      ${summaryStrip([
        { label: '전체 아이템', value: formatNumber(items.length) },
        { label: '판매 중', value: formatNumber(purchasableItems), valueColor: '#2e8b57' },
        { label: '이용권', value: formatNumber(featureItems), valueColor: '#5e35b1', meta: '기능을 여는 아이템' },
        { label: '시즌 아이템', value: formatNumber(seasonalItems), valueColor: '#2878b8' },
      ])}
      <div class="card" style="padding-bottom:14px">
        <input type="text" id="shopSearch" placeholder="이름 · 키 · 효과로 찾기"
          oninput="filterShop(this.value)"
          style="width:100%;padding:10px 14px;border:1px solid #ddd;border-radius:10px;font-size:14px">
      </div>
      ${items.length ? groupHtml : '<div class="card"><div class="empty">상점 아이템 없음</div></div>'}
      <script>
        function filterShop(q) {
          var needle = (q || '').trim().toLowerCase();
          document.querySelectorAll('tr[data-search]').forEach(function (tr) {
            tr.style.display = !needle || tr.dataset.search.indexOf(needle) !== -1 ? '' : 'none';
          });
          document.querySelectorAll('.card').forEach(function (card) {
            var rows = card.querySelectorAll('tr[data-search]');
            if (!rows.length) return;
            var any = Array.prototype.some.call(rows, function (tr) { return tr.style.display !== 'none'; });
            card.style.display = any ? '' : 'none';
          });
        }
      </script>
    `;
    return html(res, layout('상점', content, 'shop'));
  }

  // ── 시즌 ─────────────────────────────────────────────────────────────
  const SEASON_GAME_LABELS = { tichu: '티츄', skull_king: '스컬킹', mighty: '마이티' };

  // 지급이 "실패"하는 일은 없다 — grantSeasonRewards는 한 트랜잭션이라 전부
  // 들어가거나 전부 안 들어간다. 이 표가 잡으려는 건 성공했는데 결과가 이상한
  // 쪽이다: 랭커가 모자라 조용히 건너뛴 순위, 카탈로그에 없는 배너 키,
  // 지급 후 사라진 계정.
  const SEASON_ISSUE_LABEL = {
    no_recipient: '랭커 없음',
    not_granted: '미지급',
    gold_mismatch: '설정과 다른 골드',
    unknown_banner: '카탈로그에 없는 배너',
    banner_missing: '배너 아이템 없음',
    account_gone: '계정 삭제됨',
  };

  function seasonRewardAudit(audit) {
    // 랭커 부족·계정 삭제는 조치할 게 아니라 사실 전달이라 회색, 나머지는 빨강.
    const badge = (key) => {
      const info = key === 'no_recipient' || key === 'account_gone';
      const bg = info ? '#f1f1f1' : '#fdecea';
      const fg = info ? '#777' : '#c0392b';
      const bd = info ? '#e0e0e0' : '#f5c6c2';
      return `<span style="display:inline-block;background:${bg};color:${fg};
        border:1px solid ${bd};border-radius:999px;padding:1px 8px;font-size:11px;
        font-weight:700;margin-right:4px">${escapeHtml(SEASON_ISSUE_LABEL[key] || key)}</span>`;
    };
    const ok = '<span style="color:#2e8b57;font-weight:700">정상</span>';

    const gameCard = (g) => {
      if (g.rows.length === 0) return '';
      const body = g.rows.map((r) => {
        const expected = `${formatNumber(r.expected.gold)}G`
          + (r.expected.bannerKey
            ? ` + <span style="font-family:monospace;font-size:11px">${escapeHtml(r.expected.bannerKey)}</span> ${r.expected.bannerDays}일`
            : '');
        const grantedCell = r.granted
          ? `${formatNumber(r.granted.gold)}G`
            + (r.granted.bannerKey
              ? ` + <span style="font-family:monospace;font-size:11px">${escapeHtml(r.granted.bannerKey)}</span>`
              : '')
          : '<span style="color:#c0392b;font-weight:700">없음</span>';
        const bannerState = !r.granted?.bannerKey
          ? '-'
          : r.bannerItem
            ? `${r.bannerItem.isActive ? '착용 중' : '보유'} · ${formatDate(r.bannerItem.expiresAt)}까지`
            : r.bannerLapsed
              ? '<span style="color:#888">기간 만료</span>'
              : '<span style="color:#c0392b">아이템 없음</span>';
        return `<tr>
          <td style="font-weight:700">${r.rank}위</td>
          <td>${r.nickname
            ? `<a href="/tc-backstage/users/${encodeURIComponent(r.nickname)}">${escapeHtml(r.nickname)}</a>`
            : '<span style="color:#999">해당 순위 없음</span>'}</td>
          <td style="font-size:12px;color:#666">${r.rating == null ? '-' : `${formatNumber(r.rating)} · ${r.wins}승 / ${r.totalGames}판`}</td>
          <td style="font-size:12px">${expected}</td>
          <td style="font-size:12px">${grantedCell}</td>
          <td style="font-size:12px">${bannerState}</td>
          <td style="font-size:12px">${r.issues.length === 0 ? ok : r.issues.map(badge).join('')}</td>
        </tr>`;
      }).join('');
      return `<div class="card">
        <h3>${SEASON_GAME_LABELS[g.gameType] || g.gameType}
          <span style="font-size:12px;color:#888;font-weight:400">· 랭킹 스냅샷 ${formatNumber(g.rankedCount)}명</span></h3>
        <div class="table-wrap"><table>
          <tr><th>순위</th><th>닉네임</th><th>시즌 성적</th><th>설정된 보상</th><th>실제 지급</th><th>배너 상태</th><th>점검</th></tr>
          ${body}
        </table></div>
      </div>`;
    };

    const unmatchedHtml = audit.unmatched.length === 0 ? '' : `<div class="card">
      <h3 style="color:#c0392b">어느 게임 것인지 판별 못 한 지급 기록</h3>
      <div style="color:#888;font-size:12px;margin-bottom:8px">
        지급 기록에는 게임 종류가 저장되지 않아, 배너 키와 닉네임으로 역추적합니다.
        보상 설정을 지급 후에 바꿨다면 여기에 남을 수 있습니다.
      </div>
      <div class="table-wrap"><table>
        <tr><th>순위</th><th>닉네임</th><th>골드</th><th>배너</th><th>지급 시각</th></tr>
        ${audit.unmatched.map((u) => `<tr>
          <td>${u.rank}위</td>
          <td><a href="/tc-backstage/users/${encodeURIComponent(u.nickname)}">${escapeHtml(u.nickname)}</a></td>
          <td style="color:#d07a16;font-weight:600">${formatNumber(u.gold)}</td>
          <td style="font-family:monospace;font-size:12px">${escapeHtml(u.bannerKey || '-')}</td>
          <td style="font-size:12px">${formatDate(u.createdAt)}</td>
        </tr>`).join('')}
      </table></div>
    </div>`;

    const s = audit.summary;
    return `
      ${summaryStrip([
        { label: '지급 골드 합계', value: formatNumber(s.totalGold), valueColor: '#d07a16' },
        { label: '수령자', value: formatNumber(s.recipients) },
        { label: '지급 기록', value: formatNumber(s.grantedRows) },
        {
          label: '점검 필요',
          value: formatNumber(s.issueCount),
          valueColor: s.issueCount > 0 ? '#c0392b' : '#2e8b57',
        },
      ])}
      ${s.issueCount === 0
        ? '<div class="card" style="border-left:4px solid #2e8b57">설정된 보상과 실제 지급이 모두 일치합니다.</div>'
        : '<div class="card" style="border-left:4px solid #c0392b">아래 <b>점검</b> 칸에 표시된 항목은 지급이 실패한 게 아니라, 지급은 됐는데 결과가 설정과 다른 경우입니다. 필요하면 유저 상세에서 골드·아이템을 직접 조정하세요.</div>'}
      ${audit.games.map(gameCard).join('')}
      ${unmatchedHtml}
    `;
  }

  function seasonRewardEditor(action, rows, { title, note, canReset, resetAction }) {
    const byGame = SEASON_GAME_TYPES.map((gt) => ({
      gameType: gt,
      tiers: rows.filter((r) => r.game_type === gt).sort((a, b) => a.rank - b.rank),
    }));
    const tierRow = (gt, tier, i) => `<tr>
      <td><input type="hidden" name="game_type_${gt}_${i}" value="${gt}">
        <input type="number" name="rank_${gt}_${i}" value="${tier ? tier.rank : ''}" min="1" max="100"
          style="width:70px;padding:6px 8px;border:1px solid #ddd;border-radius:6px" placeholder="순위"></td>
      <td><input type="number" name="gold_${gt}_${i}" value="${tier ? tier.gold : ''}" min="0"
          style="width:110px;padding:6px 8px;border:1px solid #ddd;border-radius:6px" placeholder="0"></td>
      <td><input type="text" name="banner_${gt}_${i}" value="${escapeHtml(tier?.banner_key || '')}"
          style="width:220px;padding:6px 8px;border:1px solid #ddd;border-radius:6px;font-family:monospace;font-size:12px"
          placeholder="배너 없음"></td>
      <td><input type="number" name="days_${gt}_${i}" value="${tier ? (tier.banner_days || 30) : 30}" min="1"
          style="width:80px;padding:6px 8px;border:1px solid #ddd;border-radius:6px"></td>
    </tr>`;

    return `<form method="POST" action="${action}">
      <div class="card">
        <h3>${escapeHtml(title)}</h3>
        ${note ? `<div style="font-size:12px;color:#888;margin-bottom:12px">${note}</div>` : ''}
        ${byGame.map(({ gameType, tiers }) => `
          <div style="margin-top:16px">
            <div style="font-weight:700;margin-bottom:6px">${SEASON_GAME_LABELS[gameType] || gameType}</div>
            <div class="table-wrap"><table>
              <tr><th>순위</th><th>골드</th><th>배너 아이템 키</th><th>배너 기간(일)</th></tr>
              ${Array.from({ length: Math.max(tiers.length + 2, 5) },
                (_, i) => tierRow(gameType, tiers[i], i)).join('')}
            </table></div>
          </div>`).join('')}
        <div style="display:flex;gap:8px;align-items:center;margin-top:18px">
          <button type="submit" class="btn btn-primary">저장</button>
          <span style="font-size:12px;color:#999">순위를 비우면 그 줄은 저장되지 않습니다. 지울 때도 순위를 비우면 됩니다.</span>
        </div>
      </div>
    </form>
    ${canReset ? `<form method="POST" action="${resetAction}" style="margin-top:12px"
      onsubmit="return confirm('이 시즌 전용 설정을 지우고 기본 보상을 따르게 할까요?')">
      <button type="submit" class="btn btn-secondary" style="color:#c62828;border-color:#f0c0c0">기본 보상으로 되돌리기</button>
    </form>` : ''}`;
  }

  // Parses the flat rank_/gold_/banner_/days_ field names back into rows.
  function parseSeasonRewardBody(body) {
    const rows = [];
    for (const key of Object.keys(body)) {
      const m = key.match(/^rank_([a-z_]+)_(\d+)$/);
      if (!m) continue;
      const [, gt, i] = m;
      const rank = parseInt(body[key], 10);
      if (!Number.isFinite(rank) || rank < 1) continue;
      rows.push({
        game_type: gt,
        rank,
        gold: parseInt(body[`gold_${gt}_${i}`], 10) || 0,
        banner_key: (body[`banner_${gt}_${i}`] || '').trim() || null,
        banner_days: parseInt(body[`days_${gt}_${i}`], 10) || 30,
      });
    }
    // Last one wins if an operator types the same rank twice; the unique index
    // would otherwise reject the whole save with a constraint error.
    const seen = new Map();
    for (const r of rows) seen.set(`${r.game_type}#${r.rank}`, r);
    return [...seen.values()];
  }

  if (pathname === '/tc-backstage/seasons' && method === 'GET') {
    const seasons = (await getSeasons())?.seasons || [];
    const defaults = await getSeasonRewardConfig(null);
    const summary = SEASON_GAME_TYPES.map((gt) => {
      const tiers = defaults.rows.filter((r) => r.game_type === gt);
      return `${SEASON_GAME_LABELS[gt]} ${tiers.length}단계`;
    }).join(' · ');

    const rowsHtml = seasons.map((sn) => {
      const active = sn.status === 'active';
      return `<tr>
        <td style="font-weight:600">${escapeHtml(sn.name)}</td>
        <td style="font-size:12px">${formatDate(sn.start_at)} ~ ${formatDate(sn.end_at)}</td>
        <td>${active
          ? '<span class="badge" style="background:#e8f5e9;color:#2e7d32">진행 중</span>'
          : '<span class="badge" style="background:#f5f5f5;color:#888">종료</span>'}</td>
        <td><a href="/tc-backstage/seasons/${sn.id}/rewards" class="btn btn-secondary" style="font-size:12px;padding:5px 12px">
          ${active ? '보상 설정' : '보상 보기'}</a></td>
      </tr>`;
    }).join('');

    const content = `
      ${pageHeader('시즌', '시즌은 매월 자동으로 열리고 닫힙니다. 닫힐 때 지급할 보상을 여기서 정합니다.')}
      ${summaryStrip([
        { label: '전체 시즌', value: formatNumber(seasons.length) },
        { label: '진행 중', value: seasons.some((s) => s.status === 'active') ? '1' : '0', valueColor: '#2e8b57' },
        { label: '기본 보상', value: summary || '없음', meta: '시즌별 설정이 없으면 이걸 따릅니다' },
      ])}
      <div class="card">
        <h3>시즌 목록</h3>
        <div class="table-wrap"><table>
          <tr><th>시즌</th><th>기간</th><th>상태</th><th></th></tr>
          ${rowsHtml || '<tr><td colspan="4"><div class="empty">시즌 없음</div></td></tr>'}
        </table></div>
      </div>
      ${seasonRewardEditor('/tc-backstage/seasons/default/rewards', defaults.rows, {
        title: '기본 보상',
        note: '시즌별로 따로 정하지 않은 모든 시즌이 이 값으로 지급됩니다. 배너 키를 비우면 그 순위는 골드만 받습니다.',
        canReset: false,
      })}
    `;
    return html(res, layout('시즌', content, 'seasons'));
  }

  if (pathname === '/tc-backstage/seasons/default/rewards' && method === 'POST') {
    const body = await parseBody(req);
    await saveSeasonRewardConfig(null, parseSeasonRewardBody(body));
    return redirect(res, '/tc-backstage/seasons');
  }

  const seasonRewardMatch = pathname.match(/^\/tc-backstage\/seasons\/(\d+)\/rewards$/);
  if (seasonRewardMatch && method === 'GET') {
    const seasonId = parseInt(seasonRewardMatch[1], 10);
    const seasons = (await getSeasons())?.seasons || [];
    const season = seasons.find((s) => s.id === seasonId);
    if (!season) return html(res, layout('찾을 수 없음', '<div class="empty">시즌을 찾을 수 없습니다</div>', 'seasons'), 404);

    const cfg = await getSeasonRewardConfig(seasonId);
    const granted = await getSeasonRewardsGranted(seasonId);
    const audit = granted.length > 0 ? await getSeasonRewardAudit(seasonId) : null;
    const closed = season.status !== 'active';

    const grantedHtml = audit ? seasonRewardAudit(audit) : '';

    const content = `
      ${pageHeader(`시즌 보상: ${escapeHtml(season.name)}`,
        `${formatDate(season.start_at)} ~ ${formatDate(season.end_at)} · ${closed ? '종료된 시즌' : '진행 중'}`,
        `<a href="/tc-backstage/seasons" class="btn btn-secondary">목록으로</a>`)}
      <div class="card" style="border-left:4px solid ${cfg.custom ? '#5e35b1' : '#bbb'}">
        ${cfg.custom
          ? '이 시즌은 <b>전용 보상</b>을 씁니다.'
          : '이 시즌은 <b>기본 보상</b>을 따릅니다. 아래에서 저장하면 이 시즌 전용 설정이 만들어집니다.'}
      </div>
      ${closed
        ? '<div class="card" style="color:#888">종료된 시즌이라 설정을 바꿔도 이미 지급된 보상에는 영향이 없습니다.</div>'
        : ''}
      ${grantedHtml}
      ${seasonRewardEditor(`/tc-backstage/seasons/${seasonId}/rewards`, cfg.rows, {
        title: '이 시즌 보상',
        note: '배너 키를 비우면 그 순위는 골드만 받습니다.',
        canReset: cfg.custom,
        resetAction: `/tc-backstage/seasons/${seasonId}/rewards/reset`,
      })}
    `;
    return html(res, layout(`시즌 보상: ${season.name}`, content, 'seasons'));
  }

  if (seasonRewardMatch && method === 'POST') {
    const seasonId = parseInt(seasonRewardMatch[1], 10);
    const body = await parseBody(req);
    await saveSeasonRewardConfig(seasonId, parseSeasonRewardBody(body));
    return redirect(res, `/tc-backstage/seasons/${seasonId}/rewards`);
  }

  const seasonResetMatch = pathname.match(/^\/tc-backstage\/seasons\/(\d+)\/rewards\/reset$/);
  if (seasonResetMatch && method === 'POST') {
    const seasonId = parseInt(seasonResetMatch[1], 10);
    await clearSeasonRewardConfig(seasonId);
    return redirect(res, `/tc-backstage/seasons/${seasonId}/rewards`);
  }

  // Shop add form
  if (pathname === '/tc-backstage/shop/add' && method === 'GET') {
    const content = `
      <h1 class="page-title">아이템 추가</h1>
      <div class="card">
        ${shopForm('/tc-backstage/shop/add', {})}
      </div>
      <a href="/tc-backstage/shop" class="btn btn-secondary" style="margin-top:12px">목록으로</a>
    `;
    return html(res, layout('아이템 추가', content, 'shop'));
  }

  // Shop add process
  if (pathname === '/tc-backstage/shop/add' && method === 'POST') {
    const body = await parseBody(req);
    const data = parseShopFormBody(body);
    const result = await addShopItem(data);
    if (!result.success) {
      const content = `
        <h1 class="page-title">아이템 추가</h1>
        <div style="color:#e53935;margin-bottom:12px">${escapeHtml(result.message)}</div>
        <div class="card">
          ${shopForm('/tc-backstage/shop/add', body)}
        </div>
        <a href="/tc-backstage/shop" class="btn btn-secondary" style="margin-top:12px">목록으로</a>
      `;
      return html(res, layout('아이템 추가', content, 'shop'));
    }
    return redirect(res, '/tc-backstage/shop');
  }

  // Shop edit form
  const shopEditMatch = pathname.match(/^\/tc-backstage\/shop\/(\d+)$/);
  if (shopEditMatch && method === 'GET') {
    const item = await getShopItemById(parseInt(shopEditMatch[1]));
    if (!item) return html(res, layout('찾을 수 없음', '<div class="empty">아이템을 찾을 수 없습니다</div>', 'shop'), 404);

    const content = `
      <h1 class="page-title">수정: ${escapeHtml(item.name_ko)}</h1>
      <div class="card">
        ${shopForm('/tc-backstage/shop/' + item.id, item, true)}
      </div>
      <form method="POST" action="/tc-backstage/shop/${item.id}/delete"
            onsubmit="return confirm('정말 이 아이템을 삭제하시겠습니까? 보유한 유저의 아이템도 함께 삭제됩니다.')"
            style="margin-top:12px;display:inline-block">
        <button type="submit" class="btn btn-danger">아이템 삭제</button>
      </form>
      <a href="/tc-backstage/shop" class="btn btn-secondary" style="margin-top:12px;margin-left:8px">목록으로</a>
    `;
    return html(res, layout(`수정: ${escapeHtml(item.name_ko)}`, content, 'shop'));
  }

  // Shop edit process
  if (shopEditMatch && method === 'POST') {
    const body = await parseBody(req);
    const data = parseShopFormBody(body);
    const result = await updateShopItem(parseInt(shopEditMatch[1]), data);
    if (!result.success) {
      const item = await getShopItemById(parseInt(shopEditMatch[1]));
      const content = `
        <h1 class="page-title">수정: ${escapeHtml(item ? item.name_ko : '')}</h1>
        <div style="color:#e53935;margin-bottom:12px">${escapeHtml(result.message)}</div>
        <div class="card">
          ${shopForm('/tc-backstage/shop/' + shopEditMatch[1], body, true)}
        </div>
        <a href="/tc-backstage/shop" class="btn btn-secondary" style="margin-top:12px">목록으로</a>
      `;
      return html(res, layout('수정', content, 'shop'));
    }
    return redirect(res, '/tc-backstage/shop/' + shopEditMatch[1]);
  }

  // Flip only the sale flag. Deliberately its own route: the edit form is the
  // only place that can touch anything else, and this is the button people
  // actually press.
  const shopToggleMatch = pathname.match(/^\/tc-backstage\/shop\/(\d+)\/toggle-sale$/);
  if (shopToggleMatch && method === 'POST') {
    const id = parseInt(shopToggleMatch[1], 10);
    const item = await getShopItemById(id);
    if (item) {
      await updateShopItem(id, { is_purchasable: !item.is_purchasable });
    }
    return redirect(res, '/tc-backstage/shop');
  }

  // Shop delete
  const shopDeleteMatch = pathname.match(/^\/tc-backstage\/shop\/(\d+)\/delete$/);
  if (shopDeleteMatch && method === 'POST') {
    await deleteShopItem(parseInt(shopDeleteMatch[1]));
    return redirect(res, '/tc-backstage/shop');
  }

  // ===== Gold products (IAP) =====
  if (pathname === '/tc-backstage/gold-products' && method === 'GET') {
    const products = await getAllGoldProductsAdmin();
    const activeCount = products.filter(p => p.is_active).length;

    let tableContent;
    if (products.length > 0) {
      tableContent = `<div class="table-wrap"><table>
        <tr><th>순서</th><th>Product ID</th><th>라벨(KO)</th><th>기본</th><th>보너스</th><th>합계</th><th>플랫폼</th><th>상태</th><th></th></tr>
        ${products.map(p => `<tr>
          <td>${p.sort_order}</td>
          <td style="font-family:monospace;font-size:12px">${escapeHtml(p.product_id)}</td>
          <td>${escapeHtml(p.label_ko || '')}</td>
          <td>${formatNumber(p.gold_amount)}</td>
          <td>${formatNumber(p.bonus_gold)}</td>
          <td><b>${formatNumber((parseInt(p.gold_amount) || 0) + (parseInt(p.bonus_gold) || 0))}</b></td>
          <td>${escapeHtml(p.platform)}</td>
          <td>${p.is_active
            ? '<span class="badge" style="background:#e8f5e9;color:#2e7d32">활성</span>'
            : '<span class="badge" style="background:#f5f5f5;color:#888">비활성</span>'}</td>
          <td><a href="/tc-backstage/gold-products/${p.id}" class="btn btn-secondary">수정</a></td>
        </tr>`).join('')}
      </table></div>`;
    } else {
      tableContent = '<div class="empty">골드 상품 없음</div>';
    }

    const content = `
      ${pageHeader(
        '골드 상품 (인앱결제)',
        '활성 상품만 앱에 노출됩니다. 가격·통화는 스토어 콘솔이 통제하며 앱이 런타임에 조회합니다. 여기서는 product_id와 지급 골드량만 관리합니다.',
        `<a href="/tc-backstage/gold-products/add" class="btn btn-primary">+ 상품 추가</a>`
      )}
      ${summaryStrip([
        { label: '전체 상품', value: formatNumber(products.length) },
        { label: '활성 (앱 노출)', value: formatNumber(activeCount), valueColor: '#2e8b57' },
      ])}
      <div class="card">${tableContent}</div>
    `;
    return html(res, layout('골드상품', content, 'gold-products'));
  }

  if (pathname === '/tc-backstage/gold-products/add' && method === 'GET') {
    const content = `
      <h1 class="page-title">골드 상품 추가</h1>
      <div class="card">${goldProductForm('/tc-backstage/gold-products/add', {})}</div>
      <a href="/tc-backstage/gold-products" class="btn btn-secondary" style="margin-top:12px">목록으로</a>
    `;
    return html(res, layout('골드 상품 추가', content, 'gold-products'));
  }

  if (pathname === '/tc-backstage/gold-products/add' && method === 'POST') {
    const body = await parseBody(req);
    const data = parseGoldProductFormBody(body);
    const result = await addGoldProduct(data);
    if (!result.success) {
      const msg = GOLD_PRODUCT_MSG[result.messageKey] || '추가에 실패했습니다';
      const content = `
        <h1 class="page-title">골드 상품 추가</h1>
        <div style="color:#e53935;margin-bottom:12px">${escapeHtml(msg)}</div>
        <div class="card">${goldProductForm('/tc-backstage/gold-products/add', body)}</div>
        <a href="/tc-backstage/gold-products" class="btn btn-secondary" style="margin-top:12px">목록으로</a>
      `;
      return html(res, layout('골드 상품 추가', content, 'gold-products'));
    }
    return redirect(res, '/tc-backstage/gold-products');
  }

  const goldEditMatch = pathname.match(/^\/tc-backstage\/gold-products\/(\d+)$/);
  if (goldEditMatch && method === 'GET') {
    const product = await getGoldProductById(parseInt(goldEditMatch[1]));
    if (!product) return html(res, layout('찾을 수 없음', '<div class="empty">상품을 찾을 수 없습니다</div>', 'gold-products'), 404);
    const content = `
      <h1 class="page-title">수정: ${escapeHtml(product.product_id)}</h1>
      <div class="card">${goldProductForm('/tc-backstage/gold-products/' + product.id, product, true)}</div>
      <form method="POST" action="/tc-backstage/gold-products/${product.id}/delete"
            onsubmit="return confirm('정말 이 상품을 삭제하시겠습니까? 결제 영수증 기록(tc_iap_receipts)은 보존됩니다.')"
            style="margin-top:12px;display:inline-block">
        <button type="submit" class="btn btn-danger">상품 삭제</button>
      </form>
      <a href="/tc-backstage/gold-products" class="btn btn-secondary" style="margin-top:12px;margin-left:8px">목록으로</a>
    `;
    return html(res, layout(`수정: ${escapeHtml(product.product_id)}`, content, 'gold-products'));
  }

  if (goldEditMatch && method === 'POST') {
    const body = await parseBody(req);
    const data = parseGoldProductFormBody(body);
    const result = await updateGoldProduct(parseInt(goldEditMatch[1]), data);
    if (!result.success) {
      const msg = GOLD_PRODUCT_MSG[result.messageKey] || '수정에 실패했습니다';
      const content = `
        <h1 class="page-title">수정</h1>
        <div style="color:#e53935;margin-bottom:12px">${escapeHtml(msg)}</div>
        <div class="card">${goldProductForm('/tc-backstage/gold-products/' + goldEditMatch[1], body, true)}</div>
        <a href="/tc-backstage/gold-products" class="btn btn-secondary" style="margin-top:12px">목록으로</a>
      `;
      return html(res, layout('수정', content, 'gold-products'));
    }
    return redirect(res, '/tc-backstage/gold-products/' + goldEditMatch[1]);
  }

  const goldDeleteMatch = pathname.match(/^\/tc-backstage\/gold-products\/(\d+)\/delete$/);
  if (goldDeleteMatch && method === 'POST') {
    await deleteGoldProduct(parseInt(goldDeleteMatch[1]));
    return redirect(res, '/tc-backstage/gold-products');
  }

  // ===== IAP 결제내역 =====
  if (pathname === '/tc-backstage/iap-receipts' && method === 'GET') {
    const envF = ['production', 'sandbox'].includes(url.searchParams.get('env')) ? url.searchParams.get('env') : '';
    const statusF = ['granted', 'refunded', 'refund_failed'].includes(url.searchParams.get('status')) ? url.searchParams.get('status') : '';
    const platformF = ['ios', 'android'].includes(url.searchParams.get('platform')) ? url.searchParams.get('platform') : '';
    const q = (url.searchParams.get('q') || '').trim().slice(0, 80);
    const page = parseInt(url.searchParams.get('page') || '1', 10) || 1;

    const data = await getIapReceipts({
      environment: envF || undefined,
      status: statusF || undefined,
      platform: platformF || undefined,
      search: q || undefined,
      page,
      limit: 50,
    });

    // Banner from a prior refund POST redirect.
    const warn = url.searchParams.get('warn');
    const msg = url.searchParams.get('msg');
    let banner = '';
    if (msg === 'refunded') {
      banner = `<div class="card" style="border-left:4px solid #2e7d32;margin-bottom:14px">✅ 골드 회수 완료. 실제 결제금 환불은 Apple/Google이 별도로 처리합니다.</div>`;
    } else if (msg === 'store_refund_done') {
      banner = `<div class="card" style="border-left:4px solid #2e7d32;margin-bottom:14px">✅ <b>스토어 환불 + 골드 회수 완료</b>. Google이 실제 결제금을 유저에게 환불했고, 지급 골드도 회수됐습니다.</div>`;
    } else if (msg === 'store_refund_partial') {
      banner = `<div class="card" style="border-left:4px solid #e65100;margin-bottom:14px">⚠️ 스토어 환불은 성공했으나 <b>골드 회수 실패</b>(이미 사용 등). 결제금은 이미 유저에게 환불됨. 환불문제 큐에서 강제 회수 가능합니다.</div>`;
    } else if (msg === 'store_refund_failed') {
      const reason = escapeHtml(url.searchParams.get('reason') || '');
      banner = `<div class="card" style="border-left:4px solid #c62828;margin-bottom:14px">❌ 스토어 환불 실패: <code>${reason}</code>. 결제금·골드 모두 그대로입니다.</div>`;
    } else if (msg === 'store_refund_ios_not_supported') {
      banner = `<div class="card" style="border-left:4px solid #c62828;margin-bottom:14px">iOS 영수증은 스토어 환불을 지원하지 않습니다. 유저에게 <a href="https://reportaproblem.apple.com" target="_blank">reportaproblem.apple.com</a> 안내 후 골드만 회수 가능합니다.</div>`;
    } else if (msg === 'store_refund_no_order_id') {
      banner = `<div class="card" style="border-left:4px solid #c62828;margin-bottom:14px">orderId가 없어 스토어 환불 호출 불가. (드문 프로모/테스트 결제 케이스) 골드만 회수해주세요.</div>`;
    } else if (msg === 'already') {
      banner = `<div class="card" style="border-left:4px solid #888;margin-bottom:14px">이미 환불 처리된 건입니다.</div>`;
    } else if (msg === 'error') {
      banner = `<div class="card" style="border-left:4px solid #c62828;margin-bottom:14px">처리 중 오류가 발생했습니다.</div>`;
    } else if (warn === 'insufficient') {
      const rid = parseInt(url.searchParams.get('rid') || '0', 10) || 0;
      const cur = formatNumber(url.searchParams.get('cur') || 0);
      const grt = formatNumber(url.searchParams.get('grt') || 0);
      const nk = escapeHtml(url.searchParams.get('nick') || '');
      banner = `<div class="card" style="border-left:4px solid #c62828;margin-bottom:14px">
        <b>회수 불가</b> — <b>${nk}</b> 님이 지급 골드를 이미 사용했습니다 (보유 ${cur} / 지급 ${grt}).
        구매한 골드를 사용한 경우 회수되지 않습니다.<br>
        <span style="color:#888;font-size:13px">Apple/Google이 실제 결제금을 이미 환불했다면, 아래로 음수 허용 강제 회수가 가능합니다.</span>
        <form method="POST" action="/tc-backstage/iap-receipts/${rid}/refund" style="margin-top:10px"
              onsubmit="return confirm('보유 골드보다 많이 차감되어 잔액이 음수가 됩니다. 강제 회수할까요?')">
          <input type="hidden" name="force" value="1">
          <button type="submit" class="btn btn-danger">음수 허용 강제 회수</button>
        </form>
      </div>`;
    }

    const opt = (cur, v, label) => `<option value="${v}"${cur === v ? ' selected' : ''}>${label}</option>`;
    const filterForm = `
      <form method="GET" action="/tc-backstage/iap-receipts" class="card" style="margin-bottom:14px;display:flex;gap:10px;flex-wrap:wrap;align-items:flex-end">
        <div><div style="font-size:12px;color:#888">환경</div>
          <select name="env">${opt(envF, '', '전체')}${opt(envF, 'production', '프로덕션')}${opt(envF, 'sandbox', '샌드박스')}</select></div>
        <div><div style="font-size:12px;color:#888">상태</div>
          <select name="status">${opt(statusF, '', '전체')}${opt(statusF, 'granted', '지급됨')}${opt(statusF, 'refunded', '환불됨')}${opt(statusF, 'refund_failed', '환불문제')}</select></div>
        <div><div style="font-size:12px;color:#888">플랫폼</div>
          <select name="platform">${opt(platformF, '', '전체')}${opt(platformF, 'ios', 'iOS')}${opt(platformF, 'android', 'Android')}</select></div>
        <div><div style="font-size:12px;color:#888">검색 (닉네임/상품/거래ID)</div>
          <input type="text" name="q" value="${escapeHtml(q)}" placeholder="검색어" style="min-width:200px"></div>
        <button type="submit" class="btn btn-primary">필터</button>
        <a href="/tc-backstage/iap-receipts" class="btn btn-secondary">초기화</a>
      </form>`;

    const envBadge = (e) => e === 'sandbox'
      ? '<span class="badge" style="background:#fff3e0;color:#e65100">SANDBOX</span>'
      : '<span class="badge" style="background:#e3f2fd;color:#1565c0">PROD</span>';
    const statusBadge = (st) => {
      if (st === 'refunded') return '<span class="badge" style="background:#ffebee;color:#c62828">환불됨</span>';
      if (st === 'refund_failed') return '<span class="badge" style="background:#fff3e0;color:#e65100">환불문제</span>';
      return '<span class="badge" style="background:#e8f5e9;color:#2e7d32">지급됨</span>';
    };

    let table;
    if (data.rows.length > 0) {
      table = `<div class="table-wrap"><table>
        <tr><th>일시(KST)</th><th>닉네임</th><th>상품</th><th>플랫폼</th><th>환경</th><th>골드</th><th>거래ID</th><th>상태</th><th></th></tr>
        ${data.rows.map(r => {
          const dt = new Date(r.verified_at).toLocaleString('ko-KR', { timeZone: 'Asia/Seoul' });
          const txn = escapeHtml(String(r.transaction_id || ''));
          const txnShort = txn.length > 28 ? txn.slice(0, 28) + '…' : txn;
          const isAndroid = String(r.platform).toLowerCase() === 'android';
          const storeRefundBtn = (r.status === 'granted' && isAndroid)
            ? `<form method="POST" action="/tc-backstage/iap-receipts/${r.id}/store-refund"
                     style="display:inline-block;vertical-align:top;margin:0 6px 0 0"
                     onsubmit="return confirm('⚠️ 실제 결제금을 Google에 환불 요청하고, 골드 ${formatNumber(r.gold_granted)}G도 회수합니다.\\n환불은 되돌릴 수 없습니다. 계속할까요?')">
                 <button type="submit" class="btn btn-danger" style="background:#c62828">스토어 환불</button>
               </form>`
            : '';
          const action = r.status === 'granted'
            ? `${storeRefundBtn}<form method="POST" action="/tc-backstage/iap-receipts/${r.id}/refund"
                     style="display:inline-block;vertical-align:top;margin:0"
                     onsubmit="return confirm('이 결제의 지급 골드 ${formatNumber(r.gold_granted)}G만 회수합니다. (실제 결제금 환불은 스토어가 별도 처리됐다고 가정)\\n계속할까요?')">
                 <button type="submit" class="btn btn-secondary">골드만 회수</button>
               </form>`
            : `<span style="color:#888;font-size:12px">${r.refund_admin ? escapeHtml(r.refund_admin) : ''}${r.refunded_at ? '<br>' + new Date(r.refunded_at).toLocaleString('ko-KR', { timeZone: 'Asia/Seoul' }) : ''}</span>`;
          return `<tr>
            <td style="font-size:12px;white-space:nowrap">${dt}</td>
            <td>${escapeHtml(r.nickname)}</td>
            <td style="font-family:monospace;font-size:12px">${escapeHtml(r.product_id)}</td>
            <td>${escapeHtml(r.platform)}</td>
            <td>${envBadge(r.environment)}</td>
            <td><b>${formatNumber(r.gold_granted)}</b></td>
            <td style="font-family:monospace;font-size:11px" title="${txn}"><a href="/tc-backstage/iap-receipts/${r.id}">${txnShort}</a></td>
            <td>${statusBadge(r.status)}</td>
            <td style="white-space:nowrap"><a href="/tc-backstage/iap-receipts/${r.id}" class="btn btn-secondary" style="margin-right:6px">상세</a>${action}</td>
          </tr>`;
        }).join('')}
      </table></div>`;
    } else {
      table = '<div class="empty">결제 내역 없음</div>';
    }

    const qs = new URLSearchParams();
    if (envF) qs.set('env', envF);
    if (statusF) qs.set('status', statusF);
    if (platformF) qs.set('platform', platformF);
    if (q) qs.set('q', q);
    const baseUrl = '/tc-backstage/iap-receipts' + (qs.toString() ? '?' + qs.toString() : '');

    const content = `
      ${pageHeader(
        'IAP 결제내역',
        '인앱결제 영수증 원장. <b>환불 처리</b>는 지급한 골드를 회수할 뿐 실제 결제금은 Apple/Google이 별도로 환불합니다. 이미 사용한 골드는 회수되지 않습니다(강제 회수 시 음수 허용).'
      )}
      ${summaryStrip([
        { label: '전체 영수증', value: formatNumber(data.summary.total) },
        { label: '프로덕션', value: formatNumber(data.summary.prodCount), valueColor: '#1565c0' },
        { label: '샌드박스', value: formatNumber(data.summary.sandboxCount), valueColor: '#e65100' },
        { label: '환불됨', value: formatNumber(data.summary.refundedCount), valueColor: '#c62828' },
        { label: '프로덕션 지급 골드(순)', value: formatNumber(data.summary.prodGold), valueColor: '#2e8b57' },
      ])}
      ${banner}
      ${filterForm}
      <div class="card">${table}</div>
      ${pagination(data.page, data.total, data.limit, baseUrl)}
    `;
    return html(res, layout('결제내역', content, 'iap-receipts'));
  }

  const iapDetailMatch = pathname.match(/^\/tc-backstage\/iap-receipts\/(\d+)$/);
  if (iapDetailMatch && method === 'GET') {
    const r = await getIapReceiptById(parseInt(iapDetailMatch[1], 10));
    if (!r) return html(res, layout('찾을 수 없음', '<div class="empty">영수증을 찾을 수 없습니다</div>', 'iap-receipts'), 404);

    const fmtDt = (d) => d ? new Date(d).toLocaleString('ko-KR', { timeZone: 'Asia/Seoul' }) : '-';
    let rawStr;
    try {
      rawStr = r.raw_payload == null ? '(없음)'
        : JSON.stringify(typeof r.raw_payload === 'string' ? JSON.parse(r.raw_payload) : r.raw_payload, null, 2);
    } catch (_) {
      rawStr = String(r.raw_payload);
    }

    const row = (k, v) => `<tr><td style="color:#888;white-space:nowrap;padding-right:18px">${k}</td><td>${v}</td></tr>`;
    let refundBlock;
    if (r.status === 'granted') {
      refundBlock = `<form method="POST" action="/tc-backstage/iap-receipts/${r.id}/refund" style="margin-top:14px"
              onsubmit="return confirm('지급 골드 ${formatNumber(r.gold_granted)}G를 회수합니다. (실제 결제금 환불은 스토어가 별도 처리)\\n계속할까요?')">
           <button type="submit" class="btn btn-danger">환불 처리 (골드 회수)</button>
         </form>`;
    } else if (r.status === 'refund_failed') {
      refundBlock = `<div class="card" style="margin-top:14px;border-left:4px solid #e65100">
           <b>⚠ 환불문제 (자동 회수 실패)</b> — 스토어는 현금을 환불했으나 유저가 골드를 이미 사용해 회수하지 못했습니다.
           출처 <b>${escapeHtml(r.refund_source || '-')}</b> · 사유 <span style="font-family:monospace">${escapeHtml(r.refund_reason || '-')}</span> · 감지 ${fmtDt(r.refund_detected_at)}
           <form method="POST" action="/tc-backstage/iap-receipts/${r.id}/refund" style="margin-top:10px"
                 onsubmit="return confirm('${jsEscape(r.nickname)} 님 잔액을 음수로 만들면서 ${formatNumber(r.gold_granted)}G를 강제 회수합니다.\\n계속할까요?')">
             <input type="hidden" name="force" value="1">
             <button type="submit" class="btn btn-danger">마이너스 강제회수</button>
           </form>
           <a href="/tc-backstage/iap-refund-issues" class="btn btn-secondary" style="margin-top:10px">환불문제 큐로</a>
         </div>`;
    } else { // refunded
      refundBlock = `<div class="card" style="margin-top:14px;border-left:4px solid #c62828">
           환불 완료 · 출처 <b>${escapeHtml(r.refund_source || '-')}</b> · 처리자 <b>${escapeHtml(r.refund_admin || '-')}</b> · ${fmtDt(r.refunded_at)}
           ${r.refund_reason ? `· 사유 <span style="font-family:monospace">${escapeHtml(r.refund_reason)}</span>` : ''}
         </div>`;
    }
    const statusBadgeD = r.status === 'refunded'
      ? '<span class="badge" style="background:#ffebee;color:#c62828">환불됨</span>'
      : (r.status === 'refund_failed'
        ? '<span class="badge" style="background:#fff3e0;color:#e65100">환불문제</span>'
        : '<span class="badge" style="background:#e8f5e9;color:#2e7d32">지급됨</span>');

    const content = `
      ${pageHeader('영수증 상세 #' + r.id, '스토어 원본 검증응답(raw_payload) 포함 — 검증 통과 사유 감사용')}
      <div class="card">
        <table>
          ${row('닉네임', escapeHtml(r.nickname))}
          ${row('product_id', `<span style="font-family:monospace">${escapeHtml(r.product_id)}</span>`)}
          ${row('플랫폼', escapeHtml(r.platform))}
          ${row('환경', r.environment === 'sandbox'
            ? '<span class="badge" style="background:#fff3e0;color:#e65100">SANDBOX</span>'
            : '<span class="badge" style="background:#e3f2fd;color:#1565c0">PRODUCTION</span>')}
          ${row('지급 골드', `<b>${formatNumber(r.gold_granted)}</b>`)}
          ${row('상태', statusBadgeD)}
          ${row('거래ID', `<span style="font-family:monospace;font-size:12px;word-break:break-all">${escapeHtml(String(r.transaction_id))}</span>`)}
          ${row('검증 일시', fmtDt(r.verified_at))}
          ${row('환불 감지', fmtDt(r.refund_detected_at))}
          ${row('환불 완료', fmtDt(r.refunded_at))}
          ${row('환불 출처', escapeHtml(r.refund_source || '-'))}
          ${row('환불 처리자', escapeHtml(r.refund_admin || '-'))}
        </table>
        ${refundBlock}
      </div>
      <div class="card" style="margin-top:14px">
        <div style="color:#888;margin-bottom:8px">raw_payload (스토어 원본 응답)</div>
        <pre style="overflow:auto;background:#0d1117;color:#c9d1d9;padding:14px;border-radius:8px;font-size:12px;max-height:480px">${escapeHtml(rawStr)}</pre>
      </div>
      <a href="/tc-backstage/iap-receipts" class="btn btn-secondary" style="margin-top:14px">목록으로</a>
    `;
    return html(res, layout('영수증 #' + r.id, content, 'iap-receipts'));
  }

  const iapRefundMatch = pathname.match(/^\/tc-backstage\/iap-receipts\/(\d+)\/refund$/);
  if (iapRefundMatch && method === 'POST') {
    const body = await parseBody(req);
    const allowNegative = body && (body.force === '1' || body.force === 1);
    // Triage force-minus posts back=issues so we return to the queue.
    const base = body && body.back === 'issues'
      ? '/tc-backstage/iap-refund-issues'
      : '/tc-backstage/iap-receipts';
    const result = await refundIapReceipt({
      id: parseInt(iapRefundMatch[1], 10),
      adminUser: sessionInfo.session.username || 'admin',
      allowNegative,
    });
    if (result.success) {
      return redirect(res, base + '?msg=refunded');
    }
    if (result.reason === 'already_refunded') {
      return redirect(res, base + '?msg=already');
    }
    if (result.reason === 'needs_force') {
      return redirect(res, base + '?msg=needs_force');
    }
    if (result.reason === 'insufficient') {
      const p = new URLSearchParams({
        warn: 'insufficient',
        rid: String(iapRefundMatch[1]),
        cur: String(result.currentGold),
        grt: String(result.granted),
        nick: result.nickname || '',
      });
      return redirect(res, '/tc-backstage/iap-receipts?' + p.toString());
    }
    return redirect(res, base + '?msg=error');
  }

  // Store-side refund (Android only): real money back to user via Play
  // Developer API, then local gold clawback via autoRefundByTransaction.
  // One click = full round-trip (money + entitlement + in-game balance).
  const storeRefundMatch = pathname.match(/^\/tc-backstage\/iap-receipts\/(\d+)\/store-refund$/);
  if (storeRefundMatch && method === 'POST') {
    const id = parseInt(storeRefundMatch[1], 10);
    const rec = await getIapReceiptById(id);
    if (!rec) return redirect(res, '/tc-backstage/iap-receipts?msg=error');
    if (String(rec.platform).toLowerCase() !== 'android') {
      return redirect(res, '/tc-backstage/iap-receipts?msg=store_refund_ios_not_supported');
    }
    if (rec.status === 'refunded') {
      return redirect(res, '/tc-backstage/iap-receipts?msg=already');
    }
    if (!rec.transaction_id) {
      return redirect(res, '/tc-backstage/iap-receipts?msg=store_refund_no_order_id');
    }
    // 1) Ask Google to refund + revoke. This moves the money back to the user.
    const gr = await refundGoogleOrder(rec.transaction_id);
    if (!gr.ok) {
      console.warn(`[store-refund] Google refund failed for receipt=${id} txn=${rec.transaction_id}: ${gr.reason}`);
      const p = new URLSearchParams({ msg: 'store_refund_failed', reason: gr.reason || '' });
      return redirect(res, '/tc-backstage/iap-receipts?' + p.toString());
    }
    // 2) Local gold clawback. Mirrors what the Voided Purchases poller would
    //    do — calling it directly is faster (no 30-min wait) and idempotent
    //    if the poller later sees the same void.
    const cb = await autoRefundByTransaction({
      transactionId: rec.transaction_id,
      source: 'admin_google',
      reason: `admin_store_refund:${sessionInfo.session.username || 'admin'}`,
    });
    if (cb.success || cb.idempotent) {
      return redirect(res, '/tc-backstage/iap-receipts?msg=store_refund_done');
    }
    // Money refunded but local clawback failed (e.g. user already spent the
    // gold). Park in the issue queue so ops can decide force-minus.
    console.warn(`[store-refund] Google refunded but local clawback failed for receipt=${id}: ${cb.reason}`);
    return redirect(res, '/tc-backstage/iap-receipts?msg=store_refund_partial');
  }

  // ===== IAP 검증로그 (모든 시도) =====
  if (pathname === '/tc-backstage/iap-attempts' && method === 'GET') {
    const OUTCOMES = ['granted', 'already_granted', 'rejected', 'error', 'flagged'];
    const outcomeF = OUTCOMES.includes(url.searchParams.get('outcome')) ? url.searchParams.get('outcome') : '';
    const envF = ['production', 'sandbox'].includes(url.searchParams.get('env')) ? url.searchParams.get('env') : '';
    const platformF = ['ios', 'android'].includes(url.searchParams.get('platform')) ? url.searchParams.get('platform') : '';
    const q = (url.searchParams.get('q') || '').trim().slice(0, 80);
    const page = parseInt(url.searchParams.get('page') || '1', 10) || 1;

    const data = await getIapAttempts({
      outcome: outcomeF || undefined,
      environment: envF || undefined,
      platform: platformF || undefined,
      search: q || undefined,
      page,
      limit: 50,
    });

    const opt = (cur, v, label) => `<option value="${v}"${cur === v ? ' selected' : ''}>${label}</option>`;
    const filterForm = `
      <form method="GET" action="/tc-backstage/iap-attempts" class="card" style="margin-bottom:14px;display:flex;gap:10px;flex-wrap:wrap;align-items:flex-end">
        <div><div style="font-size:12px;color:#888">결과</div>
          <select name="outcome">${opt(outcomeF, '', '전체')}${opt(outcomeF, 'granted', '지급')}${opt(outcomeF, 'already_granted', '중복(이미지급)')}${opt(outcomeF, 'rejected', '거부')}${opt(outcomeF, 'error', '오류')}${opt(outcomeF, 'flagged', '플래그(바인딩)')}</select></div>
        <div><div style="font-size:12px;color:#888">환경</div>
          <select name="env">${opt(envF, '', '전체')}${opt(envF, 'production', '프로덕션')}${opt(envF, 'sandbox', '샌드박스')}</select></div>
        <div><div style="font-size:12px;color:#888">플랫폼</div>
          <select name="platform">${opt(platformF, '', '전체')}${opt(platformF, 'ios', 'iOS')}${opt(platformF, 'android', 'Android')}</select></div>
        <div><div style="font-size:12px;color:#888">검색 (닉네임/상품/사유/거래ID)</div>
          <input type="text" name="q" value="${escapeHtml(q)}" placeholder="검색어" style="min-width:200px"></div>
        <button type="submit" class="btn btn-primary">필터</button>
        <a href="/tc-backstage/iap-attempts" class="btn btn-secondary">초기화</a>
      </form>`;

    const outcomeBadge = (o) => {
      if (o === 'granted') return '<span class="badge" style="background:#e8f5e9;color:#2e7d32">지급</span>';
      if (o === 'already_granted') return '<span class="badge" style="background:#e3f2fd;color:#1565c0">중복</span>';
      if (o === 'error') return '<span class="badge" style="background:#fff3e0;color:#e65100">오류</span>';
      if (o === 'flagged') return '<span class="badge" style="background:#fce4ec;color:#ad1457">플래그</span>';
      return '<span class="badge" style="background:#ffebee;color:#c62828">거부</span>';
    };
    const envBadge = (e) => e === 'sandbox'
      ? '<span class="badge" style="background:#fff3e0;color:#e65100">SANDBOX</span>'
      : (e === 'production' ? '<span class="badge" style="background:#e3f2fd;color:#1565c0">PROD</span>' : '<span style="color:#bbb">-</span>');

    let table;
    if (data.rows.length > 0) {
      table = `<div class="table-wrap"><table>
        <tr><th>일시(KST)</th><th>닉네임</th><th>상품</th><th>플랫폼</th><th>환경</th><th>결과</th><th>사유</th><th>거래ID</th><th></th></tr>
        ${data.rows.map(a => {
          const dt = new Date(a.created_at).toLocaleString('ko-KR', { timeZone: 'Asia/Seoul' });
          const txn = escapeHtml(String(a.transaction_id || ''));
          const txnShort = txn.length > 22 ? txn.slice(0, 22) + '…' : (txn || '-');
          return `<tr>
            <td style="font-size:12px;white-space:nowrap">${dt}</td>
            <td>${escapeHtml(a.nickname || '-')}</td>
            <td style="font-family:monospace;font-size:12px">${escapeHtml(a.product_id || '-')}</td>
            <td>${escapeHtml(a.platform || '-')}</td>
            <td>${envBadge(a.environment)}</td>
            <td>${outcomeBadge(a.outcome)}</td>
            <td style="font-family:monospace;font-size:12px;color:#c62828">${escapeHtml(a.reason || '')}</td>
            <td style="font-family:monospace;font-size:11px" title="${txn}">${txnShort}</td>
            <td><a href="/tc-backstage/iap-attempts/${a.id}" class="btn btn-secondary">상세</a></td>
          </tr>`;
        }).join('')}
      </table></div>`;
    } else {
      table = '<div class="empty">검증 시도 기록 없음</div>';
    }

    const qs = new URLSearchParams();
    if (outcomeF) qs.set('outcome', outcomeF);
    if (envF) qs.set('env', envF);
    if (platformF) qs.set('platform', platformF);
    if (q) qs.set('q', q);
    const baseUrl = '/tc-backstage/iap-attempts' + (qs.toString() ? '?' + qs.toString() : '');

    const content = `
      ${pageHeader('IAP 검증로그', '<b>모든</b> verify_iap_purchase 시도를 결과와 무관하게 기록합니다 (지급/중복/거부/오류). 샌드박스·실결제 검증 실패 원인 진단용. 골드 지급은 결제내역(원장)을 보세요.')}
      ${summaryStrip([
        { label: '전체 시도', value: formatNumber(data.summary.total) },
        { label: '지급', value: formatNumber(data.summary.granted), valueColor: '#2e7d32' },
        { label: '중복', value: formatNumber(data.summary.dup), valueColor: '#1565c0' },
        { label: '거부', value: formatNumber(data.summary.rejected), valueColor: '#c62828' },
        { label: '오류', value: formatNumber(data.summary.error), valueColor: '#e65100' },
        { label: '플래그(바인딩)', value: formatNumber(data.summary.flagged), valueColor: '#ad1457' },
      ])}
      ${filterForm}
      <div class="card">${table}</div>
      ${pagination(data.page, data.total, data.limit, baseUrl)}
    `;
    return html(res, layout('검증로그', content, 'iap-attempts'));
  }

  if (pathname === '/tc-backstage/iap-consumption' && method === 'GET') {
    const STATUSES = ['received', 'responded', 'failed', 'skipped'];
    const statusF = STATUSES.includes(url.searchParams.get('status')) ? url.searchParams.get('status') : '';
    const q = (url.searchParams.get('q') || '').trim().slice(0, 80);
    const page = parseInt(url.searchParams.get('page') || '1', 10) || 1;

    const data = await listConsumptionRequests({
      status: statusF || undefined,
      search: q || undefined,
      page,
      limit: 50,
    });

    const opt = (cur, v, label) => `<option value="${v}"${cur === v ? ' selected' : ''}>${label}</option>`;
    const filterForm = `
      <form method="GET" action="/tc-backstage/iap-consumption" class="card" style="margin-bottom:14px;display:flex;gap:10px;flex-wrap:wrap;align-items:flex-end">
        <div><div style="font-size:12px;color:#888">회신상태</div>
          <select name="status">${opt(statusF, '', '전체')}${opt(statusF, 'received', '접수')}${opt(statusF, 'responded', '회신완료')}${opt(statusF, 'failed', '회신실패')}${opt(statusF, 'skipped', '생략')}</select></div>
        <div><div style="font-size:12px;color:#888">검색 (닉네임/상품/거래ID)</div>
          <input type="text" name="q" value="${escapeHtml(q)}" placeholder="검색어" style="min-width:200px"></div>
        <button type="submit" class="btn btn-primary">필터</button>
        <a href="/tc-backstage/iap-consumption" class="btn btn-secondary">초기화</a>
      </form>`;

    const consStatusLabel = (s) => ({ 0: '미상', 1: '미사용', 2: '일부소비', 3: '전부소비' }[s] ?? '-');
    const refPrefBadge = (p) => {
      if (p === 2) return '<span class="badge" style="background:#ffebee;color:#c62828">거절선호</span>';
      if (p === 1) return '<span class="badge" style="background:#e8f5e9;color:#2e7d32">환불권장</span>';
      if (p === 3) return '<span class="badge" style="background:#eceff1;color:#546e7a">선호없음</span>';
      return '<span style="color:#bbb">-</span>';
    };
    const respBadge = (s) => {
      if (s === 'responded') return '<span class="badge" style="background:#e8f5e9;color:#2e7d32">회신완료</span>';
      if (s === 'failed') return '<span class="badge" style="background:#ffebee;color:#c62828">회신실패</span>';
      if (s === 'skipped') return '<span class="badge" style="background:#fff3e0;color:#e65100">생략</span>';
      return '<span class="badge" style="background:#e3f2fd;color:#1565c0">접수</span>';
    };

    let table;
    if (data.rows.length > 0) {
      table = `<div class="table-wrap"><table>
        <tr><th>일시(KST)</th><th>닉네임</th><th>상품</th><th>사유</th><th>가입일수</th><th>소비상태</th><th>환불선호</th><th>회신</th><th>상세사유</th><th>거래ID</th></tr>
        ${data.rows.map(c => {
          const dt = new Date(c.created_at).toLocaleString('ko-KR', { timeZone: 'Asia/Seoul' });
          const txn = escapeHtml(String(c.transaction_id || ''));
          const txnShort = txn.length > 20 ? txn.slice(0, 20) + '…' : (txn || '-');
          return `<tr>
            <td style="font-size:12px;white-space:nowrap">${dt}</td>
            <td>${escapeHtml(c.nickname || '-')}</td>
            <td style="font-family:monospace;font-size:12px">${escapeHtml(c.product_id || '-')}</td>
            <td style="font-size:12px">${escapeHtml(c.request_reason || '-')}</td>
            <td style="text-align:right">${c.account_tenure_days != null ? c.account_tenure_days + '일' : '-'}</td>
            <td>${consStatusLabel(c.consumption_status)}</td>
            <td>${refPrefBadge(c.refund_preference)}</td>
            <td>${respBadge(c.response_status)}</td>
            <td style="font-size:12px;color:#888">${escapeHtml(c.response_detail || '')}</td>
            <td style="font-family:monospace;font-size:11px" title="${txn}">${txnShort}</td>
          </tr>`;
        }).join('')}
      </table></div>`;
    } else {
      table = '<div class="empty">환불 요청(CONSUMPTION_REQUEST) 기록 없음</div>';
    }

    const qs = new URLSearchParams();
    if (statusF) qs.set('status', statusF);
    if (q) qs.set('q', q);
    const baseUrl = '/tc-backstage/iap-consumption' + (qs.toString() ? '?' + qs.toString() : '');

    const content = `
      ${pageHeader('IAP 환불요청', 'Apple이 소비성 환불을 심사할 때 보내는 <b>CONSUMPTION_REQUEST</b> 기록입니다. 소비/계정 데이터를 Apple에 회신해 부당 환불을 견제합니다(최종 결정은 Apple). 회신은 App Store Connect API 키(<code>APPLE_ASC_*</code>) 설정 시에만 전송되며, 미설정 시 "생략"으로 기록만 됩니다.')}
      ${summaryStrip([
        { label: '전체', value: formatNumber(data.summary ? Object.values(data.summary).reduce((a, b) => a + b, 0) : 0) },
        { label: '접수', value: formatNumber(data.summary.received || 0), valueColor: '#1565c0' },
        { label: '회신완료', value: formatNumber(data.summary.responded || 0), valueColor: '#2e7d32' },
        { label: '회신실패', value: formatNumber(data.summary.failed || 0), valueColor: '#c62828' },
        { label: '생략', value: formatNumber(data.summary.skipped || 0), valueColor: '#e65100' },
      ])}
      ${filterForm}
      <div class="card">${table}</div>
      ${pagination(data.page, data.total, data.limit, baseUrl)}
    `;
    return html(res, layout('환불요청', content, 'iap-consumption'));
  }

  if (pathname === '/tc-backstage/attendance' && method === 'GET') {
    const dateF = (url.searchParams.get('date') || '').trim();
    const q = (url.searchParams.get('q') || '').trim().slice(0, 80);
    const page = parseInt(url.searchParams.get('page') || '1', 10) || 1;
    const data = await listAttendanceLog({
      date: dateF || undefined,
      search: q || undefined,
      page, limit: 50,
    });
    const headStats = await getAttendanceDashboardStats();
    const todayKST = formatDateInput(new Date());
    const shownDate = dateF || todayKST;

    // Single selected week / month attendance (default: current), navigable via
    // ?week=YYYY-MM-DD (any day in the week) and ?month=YYYY-MM. Independent of
    // the per-claim date/nickname filter below.
    const weekParam = (url.searchParams.get('week') || '').trim();
    const weekRefStr = /^\d{4}-\d{2}-\d{2}$/.test(weekParam) ? weekParam : todayKST;
    const _wref = new Date(weekRefStr + 'T00:00:00Z');
    const _mon = new Date(_wref.getTime() - ((_wref.getUTCDay() + 6) % 7) * 86400000); // Monday
    const mondayStr = _mon.toISOString().slice(0, 10);
    const weekStart = new Date(`${mondayStr}T00:00:00+09:00`);
    const weekEnd = new Date(weekStart.getTime() + 7 * 86400000);
    const sundayStr = _kstDateFmt.format(new Date(weekStart.getTime() + 6 * 86400000));
    const prevWeekStr = new Date(_mon.getTime() - 7 * 86400000).toISOString().slice(0, 10);
    const nextWeekStr = new Date(_mon.getTime() + 7 * 86400000).toISOString().slice(0, 10);

    const monthParam = (url.searchParams.get('month') || '').trim();
    const monthStr = /^\d{4}-\d{2}$/.test(monthParam) ? monthParam : todayKST.slice(0, 7);
    const [_my, _mm] = monthStr.split('-').map(Number);
    const monthStart = new Date(`${monthStr}-01T00:00:00+09:00`);
    const _nY = _mm === 12 ? _my + 1 : _my, _nM = _mm === 12 ? 1 : _mm + 1;
    const _pY = _mm === 1 ? _my - 1 : _my, _pM = _mm === 1 ? 12 : _mm - 1;
    const monthEnd = new Date(`${_nY}-${String(_nM).padStart(2, '0')}-01T00:00:00+09:00`);
    const prevMonthStr = `${_pY}-${String(_pM).padStart(2, '0')}`;
    const nextMonthStr = `${_nY}-${String(_nM).padStart(2, '0')}`;

    const [weekBd, monthBd] = await Promise.all([
      getAttendanceBreakdown(weekStart.toISOString(), weekEnd.toISOString(), { topLimit: 100 }),
      getAttendanceBreakdown(monthStart.toISOString(), monthEnd.toISOString(), { topLimit: 100 }),
    ]);
    const weekSum = (weekBd.weekly && weekBd.weekly[0]) || {};
    const weekUsers = weekBd.topUsers || [];
    const monthSum = (monthBd.monthly && monthBd.monthly[0]) || {};
    const monthUsers = monthBd.topUsers || [];

    const attNavUrl = (o) => {
      const p = new URLSearchParams();
      if (dateF) p.set('date', dateF);
      if (q) p.set('q', q);
      p.set('week', o.week != null ? o.week : mondayStr);
      p.set('month', o.month != null ? o.month : monthStr);
      return '/tc-backstage/attendance?' + p.toString();
    };
    const attUserList = (users) => users.length > 0
      ? `<div class="table-wrap"><table>
          <tr><th>닉네임</th><th>출석</th><th>7일완주</th><th>현재 연속</th><th>지급 골드</th></tr>
          ${users.map(u => `<tr>
            <td><a href="/tc-backstage/users/${encodeURIComponent(u.nickname || '')}" style="color:var(--orange-deep);text-decoration:none;font-weight:600">${escapeHtml(u.nickname || '-')}</a></td>
            <td style="font-weight:700">${formatNumber(u.claims || 0)}회</td>
            <td>${formatNumber(u.finales || 0)}</td>
            <td style="color:#2e8b57;font-weight:600">${formatNumber(u.current_streak || 0)}일</td>
            <td style="color:#b35b19;font-weight:700">${formatNumber(u.gold || 0)}</td>
          </tr>`).join('')}
        </table></div>`
      : '<div class="empty">출석한 유저 없음</div>';

    const filterForm = `
      <form method="GET" action="/tc-backstage/attendance" class="card" style="margin-bottom:14px;display:flex;gap:10px;flex-wrap:wrap;align-items:flex-end">
        <div><div style="font-size:12px;color:#888;margin-bottom:6px">날짜 (KST)</div>
          <input type="date" name="date" value="${escapeHtml(shownDate)}"></div>
        <div><div style="font-size:12px;color:#888;margin-bottom:6px">닉네임</div>
          <input type="text" name="q" value="${escapeHtml(q)}" placeholder="검색어" style="min-width:200px"></div>
        <button type="submit" class="btn btn-primary">필터</button>
        <a href="/tc-backstage/attendance" class="btn btn-secondary">초기화</a>
      </form>`;

    const dayLabel = (key) => {
      if (!key) return '-';
      const m = String(key).match(/^day_(\d+)$/);
      return m ? `${m[1]}일차` : escapeHtml(String(key));
    };
    const dayBadge = (key) => {
      const m = String(key || '').match(/^day_(\d+)$/);
      const d = m ? parseInt(m[1], 10) : 0;
      if (d === 7) return '<span class="badge" style="background:#fff3e0;color:#e65100">7일차 🎉</span>';
      if (d >= 1) return `<span class="badge" style="background:#e8f5e9;color:#2e7d32">${d}일차</span>`;
      return '<span style="color:#bbb">-</span>';
    };

    let table;
    if (data.rows.length > 0) {
      table = `<div class="table-wrap"><table>
        <tr><th>시각(KST)</th><th>닉네임</th><th>이번 일차</th><th>지급 골드</th><th>현재 streak</th><th>누적 출석</th></tr>
        ${data.rows.map(r => {
          const dt = new Date(r.created_at).toLocaleString('ko-KR', { timeZone: 'Asia/Seoul' });
          return `<tr>
            <td style="font-size:12px;white-space:nowrap">${dt}</td>
            <td><a href="/tc-backstage/users/${encodeURIComponent(r.nickname)}">${escapeHtml(r.nickname || '')}</a></td>
            <td>${dayBadge(r.day_key)}</td>
            <td style="color:#2e7d32;font-weight:700">+${formatNumber(r.gold_delta || 0)}G</td>
            <td>${formatNumber(r.current_streak || 0)}</td>
            <td>${formatNumber(r.total_claims || 0)}</td>
          </tr>`;
        }).join('')}
      </table></div>`;
    } else {
      table = `<div class="empty">${dateF ? escapeHtml(dateF) + ' ' : ''}출석 기록 없음</div>`;
    }

    const qs = new URLSearchParams();
    if (dateF) qs.set('date', dateF);
    if (q) qs.set('q', q);
    // Preserve the selected week/month so the daily-log pagination doesn't reset
    // the weekly/monthly panels back to the current period.
    if (weekParam) qs.set('week', mondayStr);
    if (monthParam) qs.set('month', monthStr);
    const baseUrl = '/tc-backstage/attendance' + (qs.toString() ? '?' + qs.toString() : '');

    const content = `
      ${pageHeader('출석 보상', '7일 사이클 출석 보상 로그. 사용자는 광고 시청 후 출석 체크하며, 골드 지급은 KST 자정 단위로 1일 1회만 가능합니다. 1~6일차 50G, 7일차 1,000G.')}
      ${summaryStrip([
        { label: '오늘 출석', value: formatNumber(headStats.todayClaims), valueColor: '#2e8b57' },
        { label: '7일차 완주', value: formatNumber(headStats.todayFinales), valueColor: '#e65100' },
        { label: '오늘 지급 골드', value: formatNumber(headStats.todayGold), valueColor: '#b35b19' },
      ])}
      <div class="grid-2col">
        <div class="card">
          <h3>주간 출석 <span style="font-size:13px;color:#8a8f98;font-weight:600">· ${mondayStr}(월) ~ ${sundayStr}(일)</span></h3>
          <div style="display:flex;gap:8px;flex-wrap:wrap;margin:10px 0 12px">
            <a href="${attNavUrl({ week: prevWeekStr })}" class="btn btn-secondary">◀ 이전 주</a>
            <a href="${attNavUrl({ week: todayKST })}" class="btn btn-secondary">이번 주</a>
            <a href="${attNavUrl({ week: nextWeekStr })}" class="btn btn-secondary">다음 주 ▶</a>
          </div>
          <div class="soft-panel">
            ${metricLine('출석 인원(고유)', `${formatNumber(weekSum.unique_claims || 0)}명`)}
            ${metricLine('총 출석', `${formatNumber(weekSum.total_claims || 0)}회`)}
            ${metricLine('7일차 완주', formatNumber(weekSum.finales || 0))}
            ${metricLine('지급 골드', `${formatNumber(weekSum.gold || 0)}G`)}
          </div>
          <div style="height:10px"></div>
          ${attUserList(weekUsers)}
        </div>
        <div class="card">
          <h3>월간 출석 <span style="font-size:13px;color:#8a8f98;font-weight:600">· ${monthStr}</span></h3>
          <div style="display:flex;gap:8px;flex-wrap:wrap;margin:10px 0 12px">
            <a href="${attNavUrl({ month: prevMonthStr })}" class="btn btn-secondary">◀ 이전 달</a>
            <a href="${attNavUrl({ month: todayKST.slice(0, 7) })}" class="btn btn-secondary">이번 달</a>
            <a href="${attNavUrl({ month: nextMonthStr })}" class="btn btn-secondary">다음 달 ▶</a>
          </div>
          <div class="soft-panel">
            ${metricLine('출석 인원(고유)', `${formatNumber(monthSum.unique_claims || 0)}명`)}
            ${metricLine('총 출석', `${formatNumber(monthSum.total_claims || 0)}회`)}
            ${metricLine('7일차 완주', formatNumber(monthSum.finales || 0))}
            ${metricLine('지급 골드', `${formatNumber(monthSum.gold || 0)}G`)}
          </div>
          <div style="height:10px"></div>
          ${attUserList(monthUsers)}
        </div>
      </div>
      <div class="subtab-copy" style="margin-top:2px">주간(월~일)·월간은 KST 기준 고유 출석 인원이며, 위 버튼으로 다른 주·달을 볼 수 있습니다. 아래는 선택한 날짜의 출석 유저별 상세 로그입니다.</div>
      ${filterForm}
      <div class="card">${table}</div>
      ${pagination(data.page, data.total, data.limit, baseUrl)}
    `;
    return html(res, layout('출석', content, 'attendance'));
  }

  const iapAttemptDetailMatch = pathname.match(/^\/tc-backstage\/iap-attempts\/(\d+)$/);
  if (iapAttemptDetailMatch && method === 'GET') {
    const a = await getIapAttemptById(parseInt(iapAttemptDetailMatch[1], 10));
    if (!a) return html(res, layout('찾을 수 없음', '<div class="empty">기록을 찾을 수 없습니다</div>', 'iap-attempts'), 404);

    let rawStr;
    try {
      rawStr = a.raw_payload == null ? '(없음 — 스토어 응답 전 단계에서 거부됨)'
        : JSON.stringify(typeof a.raw_payload === 'string' ? JSON.parse(a.raw_payload) : a.raw_payload, null, 2);
    } catch (_) {
      rawStr = String(a.raw_payload);
    }
    const fmtDt = (d) => d ? new Date(d).toLocaleString('ko-KR', { timeZone: 'Asia/Seoul' }) : '-';
    const rowR = (k, v) => `<tr><td style="color:#888;white-space:nowrap;padding-right:18px">${k}</td><td>${v}</td></tr>`;

    const content = `
      ${pageHeader('검증 시도 상세 #' + a.id, '검증 거부/오류 원인 감사 — reason과 raw_payload로 진단')}
      <div class="card">
        <table>
          ${rowR('일시', fmtDt(a.created_at))}
          ${rowR('닉네임', escapeHtml(a.nickname || '-'))}
          ${rowR('product_id', `<span style="font-family:monospace">${escapeHtml(a.product_id || '-')}</span>`)}
          ${rowR('플랫폼', escapeHtml(a.platform || '-'))}
          ${rowR('환경', escapeHtml(a.environment || '-'))}
          ${rowR('결과(outcome)', `<b>${escapeHtml(a.outcome)}</b>`)}
          ${rowR('사유(reason)', `<span style="font-family:monospace;color:#c62828">${escapeHtml(a.reason || '-')}</span>`)}
          ${rowR('거래ID', `<span style="font-family:monospace;font-size:12px;word-break:break-all">${escapeHtml(String(a.transaction_id || '-'))}</span>`)}
        </table>
      </div>
      <div class="card" style="margin-top:14px">
        <div style="color:#888;margin-bottom:8px">raw_payload (스토어 원본 응답)</div>
        <pre style="overflow:auto;background:#0d1117;color:#c9d1d9;padding:14px;border-radius:8px;font-size:12px;max-height:480px">${escapeHtml(rawStr)}</pre>
      </div>
      <a href="/tc-backstage/iap-attempts" class="btn btn-secondary" style="margin-top:14px">목록으로</a>
    `;
    return html(res, layout('검증로그 #' + a.id, content, 'iap-attempts'));
  }

  // ===== IAP 환불문제 (트리아지 큐) =====
  // Manual Google voided-purchase poll. Google has no refund webhook, so
  // normally we wait up to 30 min for the scheduled poll — this fires it now
  // to shorten the local/sandbox refund test loop. Watch /tc-backstage/logs
  // for the [GoogleVoided] result lines.
  if (pathname === '/tc-backstage/iap-refund-issues/poll-google' && method === 'POST') {
    if (typeof runGoogleVoidedPoll === 'function') {
      try {
        await runGoogleVoidedPoll();
      } catch (_) {
        return redirect(res, '/tc-backstage/iap-refund-issues?msg=poll_err');
      }
      return redirect(res, '/tc-backstage/iap-refund-issues?msg=polled');
    }
    return redirect(res, '/tc-backstage/iap-refund-issues?msg=poll_na');
  }

  if (pathname === '/tc-backstage/iap-refund-issues' && method === 'GET') {
    const page = parseInt(url.searchParams.get('page') || '1', 10) || 1;
    const data = await getRefundIssues({ page, limit: 50 });

    const msg = url.searchParams.get('msg');
    let banner = '';
    if (msg === 'refunded') banner = `<div class="card" style="border-left:4px solid #2e7d32;margin-bottom:14px">✅ 강제 회수 완료 (잔액 음수 허용). 처리된 건은 목록에서 사라집니다.</div>`;
    else if (msg === 'already') banner = `<div class="card" style="border-left:4px solid #888;margin-bottom:14px">이미 처리된 건입니다.</div>`;
    else if (msg === 'error') banner = `<div class="card" style="border-left:4px solid #c62828;margin-bottom:14px">처리 중 오류가 발생했습니다.</div>`;
    else if (msg === 'polled') banner = `<div class="card" style="border-left:4px solid #1565c0;margin-bottom:14px">▶ Google voided 폴링을 실행했습니다. 결과는 <a href="/tc-backstage/logs">서버 로그</a>의 <code>[GoogleVoided]</code> 줄에서 확인하세요. 회수된 건은 이 목록/원장에 반영됩니다.</div>`;
    else if (msg === 'poll_err') banner = `<div class="card" style="border-left:4px solid #c62828;margin-bottom:14px">폴링 실행 중 오류. 서버 로그를 확인하세요.</div>`;
    else if (msg === 'poll_na') banner = `<div class="card" style="border-left:4px solid #888;margin-bottom:14px">폴링 트리거를 사용할 수 없습니다 (서버 배선 누락).</div>`;

    const srcBadge = (s) => {
      if (s === 'apple') return '<span class="badge" style="background:#e3f2fd;color:#1565c0">Apple</span>';
      if (s === 'google') return '<span class="badge" style="background:#e8f5e9;color:#2e7d32">Google</span>';
      return `<span class="badge" style="background:#f5f5f5;color:#888">${escapeHtml(s || '-')}</span>`;
    };

    let table;
    if (data.rows.length > 0) {
      table = `<div class="table-wrap"><table>
        <tr><th>감지(KST)</th><th>닉네임</th><th>상품</th><th>플랫폼</th><th>환경</th><th>회수실패 골드</th><th>출처</th><th>사유</th><th>거래ID</th><th></th></tr>
        ${data.rows.map(r => {
          const dt = r.refund_detected_at ? new Date(r.refund_detected_at).toLocaleString('ko-KR', { timeZone: 'Asia/Seoul' }) : '-';
          const txn = escapeHtml(String(r.transaction_id || ''));
          const txnShort = txn.length > 24 ? txn.slice(0, 24) + '…' : txn;
          return `<tr>
            <td style="font-size:12px;white-space:nowrap">${dt}</td>
            <td>${escapeHtml(r.nickname)}</td>
            <td style="font-family:monospace;font-size:12px">${escapeHtml(r.product_id)}</td>
            <td>${escapeHtml(r.platform)}</td>
            <td>${r.environment === 'sandbox'
              ? '<span class="badge" style="background:#fff3e0;color:#e65100">SANDBOX</span>'
              : '<span class="badge" style="background:#e3f2fd;color:#1565c0">PROD</span>'}</td>
            <td><b style="color:#c62828">${formatNumber(r.gold_granted)}</b></td>
            <td>${srcBadge(r.refund_source)}</td>
            <td style="font-family:monospace;font-size:11px">${escapeHtml(r.refund_reason || '')}</td>
            <td style="font-family:monospace;font-size:11px" title="${txn}"><a href="/tc-backstage/iap-receipts/${r.id}">${txnShort}</a></td>
            <td>
              <form method="POST" action="/tc-backstage/iap-receipts/${r.id}/refund"
                    onsubmit="return confirm('${jsEscape(r.nickname)} 님 잔액을 음수로 만들면서 ${formatNumber(r.gold_granted)}G를 강제 회수합니다.\\n스토어가 이미 현금을 환불한 건에만 사용하세요. 계속할까요?')">
                <input type="hidden" name="force" value="1">
                <input type="hidden" name="back" value="issues">
                <button type="submit" class="btn btn-danger">마이너스 강제회수</button>
              </form>
            </td>
          </tr>`;
        }).join('')}
      </table></div>`;
    } else {
      table = '<div class="empty">처리할 환불문제 없음 — 깨끗합니다 👍</div>';
    }

    const content = `
      ${pageHeader('환불문제 트리아지',
        '스토어(Apple/Google)가 <b>현금은 환불</b>했으나 유저가 골드를 이미 사용해 <b>자동 회수에 실패</b>한 건입니다. 기본 정책상 회수 불가지만, 손실을 감수하고 잔액을 음수로 만들어 강제 회수할 수 있습니다.')}
      ${summaryStrip([
        { label: '미처리 환불문제', value: formatNumber(data.total), valueColor: data.total > 0 ? '#c62828' : '#2e8b57' },
      ])}
      ${banner}
      <div class="card" style="margin-bottom:14px;display:flex;align-items:center;gap:12px;flex-wrap:wrap">
        <form method="POST" action="/tc-backstage/iap-refund-issues/poll-google" style="margin:0">
          <button type="submit" class="btn">▶ Google 환불 즉시 폴링</button>
        </form>
        <span style="font-size:13px;opacity:.7">Google은 환불 웹훅이 없어 평소 30분 주기로 조회합니다. 샌드박스/로컬 테스트 때 기다리지 않고 지금 실행 → 결과는 서버 로그에서 확인.</span>
      </div>
      <div class="card">${table}</div>
      ${pagination(data.page, data.total, data.limit, '/tc-backstage/iap-refund-issues')}
    `;
    return html(res, layout('환불문제', content, 'iap-refund-issues'));
  }

  // ===== Maintenance =====
  if (pathname === '/tc-backstage/maintenance' && method === 'GET') {
    const config = getMaintenanceConfig ? getMaintenanceConfig() : {};
    const status = getMaintenanceStatus ? getMaintenanceStatus() : {};

    let statusText = '<span class="badge" style="background:#e8f5e9;color:#2e7d32">비활성</span>';
    if (status.maintenance) {
      statusText = '<span class="badge badge-bug">점검 중</span>';
    } else if (status.notice) {
      statusText = '<span class="badge badge-pending">안내 중</span>';
    }

    const history = await getMaintenanceHistory(50);
    const historyRows = history.map((h, i) => {
      const badge = h.action === 'set'
        ? '<span class="badge" style="background:#e3f2fd;color:#1565c0">설정</span>'
        : '<span class="badge" style="background:#ffebee;color:#c62828">초기화</span>';
      const mStart = h.maintenance_start ? new Date(h.maintenance_start).toLocaleString('ko-KR', { timeZone: 'Asia/Seoul' }) : '-';
      const mEnd = h.maintenance_end ? new Date(h.maintenance_end).toLocaleString('ko-KR', { timeZone: 'Asia/Seoul' }) : '-';
      const msg = h.message_ko ? escapeHtml(h.message_ko.length > 30 ? h.message_ko.slice(0, 30) + '...' : h.message_ko) : '-';
      const admin = escapeHtml(h.admin_user || '-');
      const created = new Date(h.created_at).toLocaleString('ko-KR', { timeZone: 'Asia/Seoul' });
      return `<tr>
        <td>${history.length - i}</td>
        <td>${badge}</td>
        <td>${mStart} ~ ${mEnd}</td>
        <td>${msg}</td>
        <td>${admin}</td>
        <td>${created}</td>
      </tr>`;
    }).join('');

    const content = `
      <h1 class="page-title">점검</h1>
      <div class="card">
        <h3>현재 상태: ${statusText}</h3>
        <form method="POST" action="/tc-backstage/maintenance" style="margin-top:16px">
          <div class="form-grid" style="grid-template-columns:160px 1fr">
            <label>안내 시작</label>
            <input type="datetime-local" name="noticeStart" value="${formatDatetimeLocal(config.noticeStart)}" style="padding:10px;border:1px solid #ddd;border-radius:8px;font-size:14px">
            <label>안내 종료</label>
            <input type="datetime-local" name="noticeEnd" value="${formatDatetimeLocal(config.noticeEnd)}" style="padding:10px;border:1px solid #ddd;border-radius:8px;font-size:14px">
            <label>점검 시작</label>
            <input type="datetime-local" name="maintenanceStart" value="${formatDatetimeLocal(config.maintenanceStart)}" style="padding:10px;border:1px solid #ddd;border-radius:8px;font-size:14px">
            <label>점검 종료</label>
            <input type="datetime-local" name="maintenanceEnd" value="${formatDatetimeLocal(config.maintenanceEnd)}" style="padding:10px;border:1px solid #ddd;border-radius:8px;font-size:14px">
            <label>안내 메시지 (한국어)</label>
            <textarea name="message_ko" rows="3" placeholder="점검 안내 메시지 (한국어)">${escapeHtml(config.message_ko || '')}</textarea>
            <label>안내 메시지 (English)</label>
            <textarea name="message_en" rows="3" placeholder="Maintenance message (English)">${escapeHtml(config.message_en || '')}</textarea>
            <label>안내 메시지 (Deutsch)</label>
            <textarea name="message_de" rows="3" placeholder="Wartungsmeldung (Deutsch)">${escapeHtml(config.message_de || '')}</textarea>
          </div>
          <div style="margin-top:16px;display:flex;gap:8px">
            <button type="submit" class="btn btn-primary">저장</button>
          </div>
        </form>
        <form method="POST" action="/tc-backstage/maintenance/clear" style="margin-top:12px">
          <button type="submit" class="btn btn-danger" onclick="return confirm('점검 설정을 초기화하시겠습니까?')">전체 초기화</button>
        </form>
      </div>

      <div class="card" style="margin-top:20px">
        <h3>점검 히스토리</h3>
        <div class="table-responsive" style="margin-top:12px">
          <table>
            <thead><tr>
              <th>#</th><th>작업</th><th>점검 시간</th><th>메시지</th><th>관리자</th><th>일시</th>
            </tr></thead>
            <tbody>${historyRows || '<tr><td colspan="6" style="text-align:center;color:#999">기록 없음</td></tr>'}</tbody>
          </table>
        </div>
      </div>
    `;
    return html(res, layout('점검', content, 'maintenance'));
  }

  if (pathname === '/tc-backstage/maintenance' && method === 'POST') {
    if (setMaintenanceConfig) {
      const body = await parseBody(req);
      const config = {
        // Same KST→UTC fix as the shop sale window — these were being saved
        // as the raw naive input, landing 9 hours later than the admin set.
        noticeStart: parseKstDateTimeInput(body.noticeStart),
        noticeEnd: parseKstDateTimeInput(body.noticeEnd),
        maintenanceStart: parseKstDateTimeInput(body.maintenanceStart),
        maintenanceEnd: parseKstDateTimeInput(body.maintenanceEnd),
        message_ko: body.message_ko || '',
        message_en: body.message_en || '',
        message_de: body.message_de || '',
      };
      setMaintenanceConfig(config);
      await insertMaintenanceHistory({ action: 'set', config, adminUser: sessionInfo.session.username });
    }
    return redirect(res, '/tc-backstage/maintenance');
  }

  if (pathname === '/tc-backstage/maintenance/clear' && method === 'POST') {
    if (setMaintenanceConfig) {
      setMaintenanceConfig({
        noticeStart: null,
        noticeEnd: null,
        maintenanceStart: null,
        maintenanceEnd: null,
        message_ko: '',
        message_en: '',
        message_de: '',
      });
      await insertMaintenanceHistory({ action: 'clear', config: {}, adminUser: sessionInfo.session.username });
    }
    return redirect(res, '/tc-backstage/maintenance');
  }


  // ===== Bank-transfer deposits =====
  if (pathname === '/tc-backstage/deposits' && method === 'GET') {
    const filter = ['pending', 'approved', 'rejected', 'all']
      .includes(url.searchParams.get('status'))
      ? url.searchParams.get('status') : 'pending';
    const rows = await getBankDeposits({ status: filter, limit: 200 });
    const pending = await countPendingBankDepositsAll();

    // One transfer, two claims. Nothing stops two DIFFERENT accounts from
    // claiming the same deposit — the per-player lock only prevents one
    // account queueing twice — so the bank statement is the only thing that
    // can tell them apart, and it shows a single line. Flag collisions
    // loudly: approving both is how one ₩3,900 transfer pays out twice.
    const dupKey = (r) => `${(r.depositor || '').trim()}|${r.price_krw}`;
    const pendingByKey = new Map();
    for (const r of rows) {
      if (r.status !== 'pending') continue;
      pendingByKey.set(dupKey(r), (pendingByKey.get(dupKey(r)) || 0) + 1);
    }
    const done = url.searchParams.get('done');

    const tab = (key, label) => `<a href="/tc-backstage/deposits?status=${key}"
        style="padding:6px 14px;border:1px solid ${filter === key ? '#0f6c5c' : '#ddd'};
               background:${filter === key ? '#d9eee7' : '#fff'};color:#1f2328;
               border-radius:8px;text-decoration:none;font-size:13px">${label}</a>`;

    const body = rows.length === 0
      ? '<div class="empty">해당하는 요청이 없습니다</div>'
      : `<div class="table-responsive"><table>
          <thead><tr>
            <th>요청시각</th><th>계정</th><th>입금자명</th><th>상품</th>
            <th style="text-align:right">금액</th><th style="text-align:right">지급골드</th>
            <th>상태</th><th>처리</th>
          </tr></thead>
          <tbody>${rows.map((r) => {
            const badge = r.status === 'pending'
              ? '<span class="badge" style="background:#fff3e0;color:#b26a00">대기</span>'
              : r.status === 'approved'
              ? '<span class="badge" style="background:#e8f5e9;color:#2e7d32">지급완료</span>'
              : '<span class="badge" style="background:#ffebee;color:#c62828">반려</span>';
            const handled = r.handled_at
              ? `<div style="font-size:11px;color:#6c727f">${escapeHtml(r.handled_by || '')} · ${formatDate(r.handled_at)}</div>`
              : '';
            const actions = r.status !== 'pending'
              ? (r.admin_note ? `<div style="font-size:11px;color:#6c727f">${escapeHtml(r.admin_note)}</div>` : '—')
              : `<div style="display:flex;gap:6px;align-items:center;flex-wrap:wrap">
                   <form method="POST" action="/tc-backstage/deposits/approve" style="margin:0"
                         onsubmit="return confirm('${escapeHtml(r.nickname)}님에게 ${Number(r.gold_amount).toLocaleString()}G를 지급합니다. 입금 내역을 확인하셨나요?')">
                     <input type="hidden" name="id" value="${r.id}">
                     <input type="hidden" name="status" value="${filter}">
                     <button type="submit" class="btn btn-primary">입금 확인</button>
                   </form>
                   <form method="POST" action="/tc-backstage/deposits/reject" style="margin:0;display:flex;gap:4px"
                         onsubmit="return confirm('이 요청을 반려합니다. 골드는 지급되지 않습니다.')">
                     <input type="hidden" name="id" value="${r.id}">
                     <input type="hidden" name="status" value="${filter}">
                     <input type="text" name="note" placeholder="반려 사유(선택)"
                            style="width:130px;padding:5px 8px;border:1px solid #ddd;border-radius:6px;font-size:12px">
                     <button type="submit" class="btn btn-secondary">반려</button>
                   </form>
                 </div>`;
            const clash = r.status === 'pending' && pendingByKey.get(dupKey(r)) > 1;
            return `<tr${clash ? ' style="background:#fff8e1"' : ''}>
              <td style="white-space:nowrap">${formatDate(r.created_at)}${
                clash
                  ? `<div style="font-size:11px;color:#c62828;font-weight:700">⚠ 동일 입금자·금액 ${pendingByKey.get(dupKey(r))}건</div>`
                  : ''}</td>
              <td><b>${escapeHtml(r.nickname)}</b>
                  <div style="font-size:11px;color:#6c727f">보유 ${Number(r.current_gold || 0).toLocaleString()}G</div></td>
              <td>${escapeHtml(r.depositor)}</td>
              <td style="font-size:12px">${escapeHtml(r.product_id)}</td>
              <td style="text-align:right;white-space:nowrap">₩${Number(r.price_krw).toLocaleString()}</td>
              <td style="text-align:right;white-space:nowrap"><b>${Number(r.gold_amount).toLocaleString()}</b></td>
              <td>${badge}${handled}</td>
              <td>${actions}</td>
            </tr>`;
          }).join('')}</tbody>
        </table></div>`;

    const content = `
      <h1 class="page-title">입금 확인 요청</h1>
      ${done === 'approved' ? '<div style="color:#2e7d32;margin-bottom:12px;font-weight:600">지급 완료했습니다.</div>' : ''}
      ${done === 'rejected' ? '<div style="color:#c62828;margin-bottom:12px;font-weight:600">반려했습니다.</div>' : ''}
      ${done === 'conflict' ? '<div style="color:#c62828;margin-bottom:12px;font-weight:600">이미 처리된 요청입니다. 목록을 새로고침했습니다.</div>' : ''}
      ${done === 'error' ? '<div style="color:#c62828;margin-bottom:12px;font-weight:600">처리 중 오류가 발생했습니다.</div>' : ''}
      <div class="card">
        <p style="font-size:13px;color:#6c727f;margin-bottom:10px">
          웹 상점에서 계좌이체 후 [입금 확인]을 누른 요청입니다.
          <b>은행 입금 내역을 직접 확인한 뒤</b> 승인하세요 — 승인하면 즉시 골드가 지급됩니다.
          입금 <b>1건당 요청 1건</b>만 승인하세요. 같은 입금자명·금액으로 여러 건이 올라오면
          <b style="color:#c62828">⚠ 표시</b>가 붙습니다 — 통장에 실제로 몇 건이 찍혔는지 세어보고,
          모자라면 나머지는 반려하세요.
          지급 기록은 유저의 골드 내역에 <b>"입금 확인"</b>으로 남습니다(관리자 지급과 구분됨).
        </p>
        <div style="display:flex;gap:6px;margin-bottom:14px;flex-wrap:wrap">
          ${tab('pending', `대기 ${pending}`)}${tab('approved', '지급완료')}${tab('rejected', '반려')}${tab('all', '전체')}
        </div>
        ${body}
      </div>`;
    return html(res, layout('입금확인', content, 'deposits', pending));
  }

  if (pathname === '/tc-backstage/deposits/approve' && method === 'POST') {
    const body = await parseBody(req);
    const back = ['pending', 'approved', 'rejected', 'all'].includes(body.status)
      ? body.status : 'pending';
    const result = await approveBankDeposit(
      parseInt(body.id, 10), sessionInfo.session.username || 'admin');
    // Same notification the manual gold tool sends. Fire-and-forget: a push
    // problem must never undo a payout that already committed.
    if (result.success && sendPushNotification) {
      try {
        const user = await getUserDetail(result.nickname);
        if (user && user.fcm_token && user.push_enabled !== false) {
          await sendPushNotification(
            user.fcm_token,
            '입금이 확인되었어요',
            `+${Number(result.gold).toLocaleString()} 골드가 지급되었어요.`,
            { event: 'bank_deposit', nickname: result.nickname,
              actor: sessionInfo.session.username || 'admin' }
          );
        }
      } catch (e) {
        console.error('[ADMIN] deposit-approve push failed:', e.message);
      }
    }
    return redirect(res, `/tc-backstage/deposits?status=${back}&done=${
      result.success ? 'approved' : (result.message === 'already_handled' ? 'conflict' : 'error')}`);
  }

  if (pathname === '/tc-backstage/deposits/reject' && method === 'POST') {
    const body = await parseBody(req);
    const back = ['pending', 'approved', 'rejected', 'all'].includes(body.status)
      ? body.status : 'pending';
    const result = await rejectBankDeposit(
      parseInt(body.id, 10), sessionInfo.session.username || 'admin', body.note || '');
    return redirect(res, `/tc-backstage/deposits?status=${back}&done=${
      result.success ? 'rejected' : (result.message === 'already_handled' ? 'conflict' : 'error')}`);
  }

  // ===== Settings =====
  if (pathname === '/tc-backstage/settings' && method === 'GET') {
    const [eulaKo, eulaEn, eulaDe] = await Promise.all([
      getConfig('eula_content_ko'), getConfig('eula_content_en'), getConfig('eula_content_de'),
    ]);
    const [privacyKo, privacyEn, privacyDe] = await Promise.all([
      getConfig('privacy_policy_ko'), getConfig('privacy_policy_en'), getConfig('privacy_policy_de'),
    ]);
    const [minVersionRaw, latestVersionRaw] = await Promise.all([
      getConfig('min_version'),
      getConfig('latest_version'),
    ]);
    const minVersion = minVersionRaw || '';
    const latestVersion = latestVersionRaw || '';
    // Bank transfer account shown in the WEB shop only. Stored as JSON in one
    // config row; a bad value must render an empty form, not a 500.
    let bank = {
      enabled: false, bank: '', account: '', holder: '', note: '', channelUrl: '',
    };
    try {
      const raw = await getConfig('bank_deposit');
      if (raw) bank = { ...bank, ...JSON.parse(raw) };
    } catch { /* keep the blank default */ }
    const saved = url.searchParams.get('saved');

    const langTabs = (baseId, values) => {
      const langs = [
        { code: 'ko', label: '한국어' },
        { code: 'en', label: 'English' },
        { code: 'de', label: 'Deutsch' },
      ];
      const tabButtons = langs.map((l, i) => `
        <button type="button" class="lang-tab ${i === 0 ? 'active' : ''}" data-target="${baseId}-${l.code}"
          style="padding:6px 14px;border:1px solid #ddd;background:${i === 0 ? '#6c63ff' : '#fff'};color:${i === 0 ? '#fff' : '#333'};border-radius:6px;cursor:pointer;font-size:13px">
          ${l.label}
        </button>`).join('');
      const tabPanels = langs.map((l, i) => `
        <div id="${baseId}-${l.code}" class="lang-panel" style="display:${i === 0 ? 'block' : 'none'}">
          <textarea name="${baseId}_${l.code}" rows="20" style="font-size:13px;line-height:1.6">${escapeHtml(values[l.code] || '')}</textarea>
        </div>`).join('');
      return `
        <div style="display:flex;gap:6px;margin-bottom:10px">${tabButtons}</div>
        ${tabPanels}
      `;
    };

    const content = `
      <h1 class="page-title">설정</h1>
      ${saved ? '<div style="color:#4caf50;margin-bottom:12px;font-weight:600">저장되었습니다.</div>' : ''}
      <div class="card">
        <h3>강제 업데이트 최소 버전</h3>
        <p style="font-size:13px;color:#888;margin-bottom:8px">이 버전 미만의 앱은 강제 업데이트 팝업이 표시됩니다. (예: 2.0.1)</p>
        <form method="POST" action="/tc-backstage/settings/min-version" style="display:flex;align-items:center;gap:8px">
          <input type="text" name="min_version" value="${escapeHtml(minVersion)}" placeholder="예: 2.0.1" style="width:200px;padding:8px 12px;border:1px solid #ddd;border-radius:8px;font-size:14px">
          <button type="submit" class="btn btn-primary">저장</button>
        </form>
      </div>
      <div class="card">
        <h3>계좌이체 입금 계좌 (웹 상점 전용)</h3>
        <p style="font-size:13px;color:#888;margin-bottom:8px">
          웹(<code>/play</code>) 골드 충전 화면에만 표시됩니다. 앱(iOS/Android)에는 절대 노출되지 않습니다 —
          스토어 정책상 앱 내 디지털 재화는 인앱결제만 허용되므로 여기에 계좌를 넣어도 앱에는 나가지 않습니다.<br>
          이용자가 [입금 확인]을 누르면 <b>문의 목록에 <code>[입금확인]</code> 글이 쌓이고 어드민에게 푸시가 갑니다.</b>
          골드는 자동 지급되지 않습니다 — 입금 내역을 직접 확인한 뒤 유저 상세에서 골드를 지급하세요.
        </p>
        <form method="POST" action="/tc-backstage/settings/bank-deposit">
          <div style="display:flex;gap:8px;flex-wrap:wrap;align-items:center;margin-bottom:8px">
            <label style="display:flex;align-items:center;gap:6px;font-size:14px">
              <input type="checkbox" name="enabled" value="on" ${bank.enabled === true ? 'checked' : ''}>
              웹 상점에 표시
            </label>
            <input type="text" name="bank" value="${escapeHtml(bank.bank || '')}" placeholder="은행 (예: 카카오뱅크)" style="width:190px;padding:8px 12px;border:1px solid #ddd;border-radius:8px;font-size:14px">
            <input type="text" name="account" value="${escapeHtml(bank.account || '')}" placeholder="계좌번호" style="width:230px;padding:8px 12px;border:1px solid #ddd;border-radius:8px;font-size:14px">
            <input type="text" name="holder" value="${escapeHtml(bank.holder || '')}" placeholder="예금주" style="width:150px;padding:8px 12px;border:1px solid #ddd;border-radius:8px;font-size:14px">
          </div>
          <div style="display:flex;gap:8px;align-items:center;margin-bottom:8px">
            <input type="text" name="note" value="${escapeHtml(bank.note || '')}" placeholder="안내 문구 (예: 실제 입금하신 분 성함을 정확히 입력해 주세요)" style="flex:1;min-width:260px;padding:8px 12px;border:1px solid #ddd;border-radius:8px;font-size:14px">
          </div>
          <div style="display:flex;gap:8px;align-items:center">
            <input type="text" name="channelUrl" value="${escapeHtml(bank.channelUrl || '')}" placeholder="카카오 채널 채팅 URL (예: https://pf.kakao.com/_abcdEF/chat)" style="flex:1;min-width:260px;padding:8px 12px;border:1px solid #ddd;border-radius:8px;font-size:14px">
            <button type="submit" class="btn btn-primary">저장</button>
          </div>
          <p style="font-size:12px;color:#6c727f;margin-top:8px">
            채널 URL을 넣으면 웹 상점 계좌 안내에 <b>[카카오 채널로 문의]</b> 버튼이 뜹니다.
            문의 기능은 파일·이미지를 못 받으므로, 이체확인증을 받아야 할 때 이 경로를 씁니다.
            <b>https://</b> 로 시작해야 저장됩니다.
          </p>
        </form>
      </div>
      <div class="card">
        <h3>최신 버전 (소프트 업데이트)</h3>
        <p style="font-size:13px;color:#888;margin-bottom:8px">이 버전 미만의 앱은 설정 화면에 "최신 버전이 아닙니다" 안내와 스토어 이동 버튼이 표시됩니다. 강제 업데이트는 아닙니다. (예: 2.1.0)</p>
        <form method="POST" action="/tc-backstage/settings/latest-version" style="display:flex;align-items:center;gap:8px">
          <input type="text" name="latest_version" value="${escapeHtml(latestVersion)}" placeholder="예: 2.1.0" style="width:200px;padding:8px 12px;border:1px solid #ddd;border-radius:8px;font-size:14px">
          <button type="submit" class="btn btn-primary">저장</button>
        </form>
      </div>
      ${(() => {
        const att = getAttendancePushSwitch ? getAttendancePushSwitch() : null;
        if (!att) return '';
        return `<div class="card">
        <h3>출석 알림</h3>
        <p style="font-size:13px;color:#888;margin-bottom:8px">
          아직 출석보상을 받지 않은 사람에게 <b>저녁 7시</b>에 보냅니다. 7시는
          받는 사람의 기기 시각 기준이고, 시간대를 올리지 않은 옛 앱은 한국어
          사용자만 KST 로 봅니다. 이벤트·혜택 알림에 동의하고 출석 알림을 켜 둔
          사람에게만 나갑니다.
        </p>
        <p style="font-size:13px;color:#888;margin-bottom:8px">
          끄면 그 즉시 발송이 멈춥니다. 문구가 잘못 나갔거나 시간대가 이상할 때
          코드를 고쳐 다시 배포하는 대신 여기서 멈추라고 둔 스위치입니다 —
          매일 저녁 나가는 알림이라 하루가 아깝습니다. <b>고친 뒤 다시 켜는 것을
          잊지 마세요.</b>
        </p>
        <div style="display:flex;align-items:center;gap:12px;flex-wrap:wrap">
          <div>현재 상태:
            ${att.enabled
              ? '<span class="badge" style="background:#e8f5e9;color:#2e7d32">발송 중</span>'
              : '<span class="badge" style="background:#ffebee;color:#c62828">발송 안 함</span>'}
          </div>
          <form method="POST" action="/tc-backstage/settings/attendance-push" style="margin-left:auto">
            <input type="hidden" name="enabled" value="${att.enabled ? 'off' : 'on'}">
            <button type="submit" class="btn ${att.enabled ? 'btn-secondary' : 'btn-primary'}">
              ${att.enabled ? '발송 끄기' : '발송 켜기'}
            </button>
          </form>
        </div>
      </div>`;
      })()}
      ${(() => {
        const scr = getPhotoScreening ? getPhotoScreening() : null;
        if (!scr) return '';
        return `<div class="card">
        <h3>프로필 사진 자동 검수</h3>
        <p style="font-size:13px;color:#888;margin-bottom:8px">
          업로드된 프로필 사진을 Google Cloud Vision SafeSearch로 검사합니다.
          <b>끄면 검사 없이 그대로 등록됩니다</b> — 개인정보처리방침과 스토어 심사 문서에는
          "모든 업로드는 자동 검수를 거친다"고 적혀 있으니, 끈 상태로 두지 마세요.
        </p>
        ${scr.hasCredentials
          ? ''
          : '<div style="color:#e53935;font-weight:600;margin-bottom:8px">Vision 자격증명(VISION_SA_* 또는 GOOGLE_PLAY_SA_*)이 서버에 없습니다. 켜도 동작하지 않습니다.</div>'}
        <div style="display:flex;align-items:center;gap:12px;flex-wrap:wrap">
          <div>현재 상태:
            ${scr.enabled
              ? '<span class="badge" style="background:#e8f5e9;color:#2e7d32">검수 중</span>'
              : '<span class="badge" style="background:#ffebee;color:#c62828">검수 안 함</span>'}
          </div>
          <form method="POST" action="/tc-backstage/settings/photo-screening" style="margin-left:auto">
            <input type="hidden" name="enabled" value="${scr.enabled ? 'off' : 'on'}">
            <button type="submit" class="btn ${scr.enabled ? 'btn-secondary' : 'btn-primary'}">
              ${scr.enabled ? '검수 끄기' : '검수 켜기'}
            </button>
          </form>
        </div>
      </div>`;
      })()}
      ${(() => {
        if (!getCustomTitleWords) return '';
        const words = getCustomTitleWords();
        return `<div class="card">
        <h3>커스텀 칭호 금지어</h3>
        <p style="font-size:13px;color:#888;margin-bottom:8px">
          한 줄에 하나. 칭호 전체를 소문자로 만든 뒤 <b>포함</b> 여부로 검사하므로
          "gm"은 "gmt"도 막습니다. 비우고 저장하면 기본 목록으로 돌아갑니다.
          (현재 ${words.length}개)
        </p>
        <form method="POST" action="/tc-backstage/settings/custom-title-words">
          <textarea name="words" rows="10" style="width:100%;font-family:monospace;font-size:13px">${escapeHtml(words.join('\n'))}</textarea>
          <div style="margin-top:8px"><button type="submit" class="btn btn-primary">저장</button></div>
        </form>
      </div>`;
      })()}
      <div class="card">
        <h3>EULA / 이용약관</h3>
        <p style="font-size:13px;color:#888;margin-bottom:8px">ko/de 사용자는 해당 언어를 받습니다. 그 외 모든 locale은 English 버전을 받습니다.</p>
        <form method="POST" action="/tc-backstage/settings/eula" data-tabs-form>
          ${langTabs('eula_content', { ko: eulaKo, en: eulaEn, de: eulaDe })}
          <div style="margin-top:12px"><button type="submit" class="btn btn-primary">저장</button></div>
        </form>
      </div>
      <div class="card">
        <h3>개인정보처리방침</h3>
        <p style="font-size:13px;color:#888;margin-bottom:8px">ko/de 사용자는 해당 언어를 받습니다. 그 외 모든 locale은 English 버전을 받습니다.</p>
        <form method="POST" action="/tc-backstage/settings/privacy" data-tabs-form>
          ${langTabs('privacy_policy', { ko: privacyKo, en: privacyEn, de: privacyDe })}
          <div style="margin-top:12px"><button type="submit" class="btn btn-primary">저장</button></div>
        </form>
      </div>
      <script>
        document.querySelectorAll('[data-tabs-form]').forEach(form => {
          form.querySelectorAll('.lang-tab').forEach(btn => {
            btn.addEventListener('click', () => {
              const targetId = btn.dataset.target;
              form.querySelectorAll('.lang-tab').forEach(b => {
                b.classList.remove('active');
                b.style.background = '#fff';
                b.style.color = '#333';
              });
              btn.classList.add('active');
              btn.style.background = '#6c63ff';
              btn.style.color = '#fff';
              form.querySelectorAll('.lang-panel').forEach(p => {
                p.style.display = p.id === targetId ? 'block' : 'none';
              });
            });
          });
        });
      </script>
    `;
    return html(res, layout('설정', content, 'settings'));
  }

  if (pathname === '/tc-backstage/settings/min-version' && method === 'POST') {
    const body = await parseBody(req);
    await updateConfig('min_version', (body.min_version || '').trim());
    return redirect(res, '/tc-backstage/settings?saved=1');
  }

  if (pathname === '/tc-backstage/settings/latest-version' && method === 'POST') {
    const body = await parseBody(req);
    await updateConfig('latest_version', (body.latest_version || '').trim());
    return redirect(res, '/tc-backstage/settings?saved=1');
  }

  if (pathname === '/tc-backstage/settings/bank-deposit' && method === 'POST') {
    const body = await parseBody(req);
    const trim = (v, n) => String(v || '').trim().slice(0, n);
    const bankName = trim(body.bank, 40);
    const account = trim(body.account, 60);
    // Turning it on without both fields would publish a half-filled account
    // panel; the server's reader rejects it anyway, so refuse it here where
    // the admin can see why.
    const enabled = body.enabled === 'on' && !!bankName && !!account;
    const channelUrl = trim(body.channelUrl, 200);
    await updateConfig('bank_deposit', JSON.stringify({
      enabled,
      bank: bankName,
      account,
      holder: trim(body.holder, 40),
      note: trim(body.note, 300),
      // Anything not https is dropped rather than stored and filtered later,
      // so what the admin sees on reload is what the client will get.
      channelUrl: channelUrl.startsWith('https://') ? channelUrl : '',
    }));
    return redirect(res, '/tc-backstage/settings?saved=1');
  }

  if (pathname === '/tc-backstage/settings/attendance-push' && method === 'POST') {
    const body = await parseBody(req);
    if (setAttendancePushSwitch) await setAttendancePushSwitch(body.enabled === 'on');
    return redirect(res, '/tc-backstage/settings?saved=1');
  }

  if (pathname === '/tc-backstage/settings/photo-screening' && method === 'POST') {
    const body = await parseBody(req);
    if (setPhotoScreening) await setPhotoScreening(body.enabled === 'on');
    return redirect(res, '/tc-backstage/settings?saved=1');
  }

  if (pathname === '/tc-backstage/settings/custom-title-words' && method === 'POST') {
    const body = await parseBody(req);
    if (setCustomTitleWords) await setCustomTitleWords(body.words || '');
    return redirect(res, '/tc-backstage/settings?saved=1');
  }

  if (pathname === '/tc-backstage/settings/eula' && method === 'POST') {
    const body = await parseBody(req);
    await Promise.all([
      updateConfig('eula_content_ko', body.eula_content_ko || ''),
      updateConfig('eula_content_en', body.eula_content_en || ''),
      updateConfig('eula_content_de', body.eula_content_de || ''),
    ]);
    return redirect(res, '/tc-backstage/settings?saved=1');
  }

  if (pathname === '/tc-backstage/settings/privacy' && method === 'POST') {
    const body = await parseBody(req);
    await Promise.all([
      updateConfig('privacy_policy_ko', body.privacy_policy_ko || ''),
      updateConfig('privacy_policy_en', body.privacy_policy_en || ''),
      updateConfig('privacy_policy_de', body.privacy_policy_de || ''),
    ]);
    return redirect(res, '/tc-backstage/settings?saved=1');
  }

  // Room detail
  const roomDetailMatch = pathname.match(/^\/tc-backstage\/rooms\/([^/]+)$/);
  if (roomDetailMatch && method === 'GET') {
    const roomId = decodeURIComponent(roomDetailMatch[1]);
    if (!lobby) return html(res, layout('방', '<div class="empty">로비를 사용할 수 없습니다</div>'), 404);
    const room = lobby.getRoom(roomId);
    if (!room) return html(res, layout('방', '<div class="empty">방을 찾을 수 없습니다 (이미 닫혔을 수 있음)</div>'), 404);

    const roomState = room.getState();
    const game = room.game;

    // Players table
    const isTichuGame = room.gameType === 'tichu';
    const isMightyGame = room.gameType === 'mighty';
    const playersHtml = roomState.players.map((p, i) => {
      if (!p) {
        const colspan = isTichuGame ? 6 : isMightyGame ? 5 : 4;
        return `<tr><td>슬롯 ${i}</td><td colspan="${colspan}" style="color:#999">비어있음</td></tr>`;
      }
      const statusBadges = [];
      if (p.isHost) statusBadges.push('<span class="badge badge-resolved">방장</span>');
      if (p.isBot) statusBadges.push('<span class="badge" style="background:#f3e5f5;color:#6a1b9a">봇</span>');
      if (!p.connected) statusBadges.push('<span class="badge badge-pending">연결 끊김</span>');
      if (p.isReady) statusBadges.push('<span class="badge" style="background:#e8f5e9;color:#2e7d32">준비</span>');

      if (isTichuGame) {
        const teamLabel = (i === 0 || i === 2) ? '<span class="badge" style="background:#e3f2fd;color:#1565c0">Team A</span>' : '<span class="badge" style="background:#fce4ec;color:#c62828">Team B</span>';
        let cardCount = '-';
        let tichu = '';
        let finished = '';
        if (game) {
          const hand = game.hands[p.id];
          cardCount = hand ? hand.length : 0;
          if (game.largeTichuDeclarations.includes(p.id)) tichu = '<span class="badge" style="background:#ffebee;color:#c62828">라지 티츄</span>';
          else if (game.smallTichuDeclarations.includes(p.id)) tichu = '<span class="badge" style="background:#fff3e0;color:#e65100">스몰 티츄</span>';
          const finishPos = game.finishOrder.indexOf(p.id);
          if (finishPos !== -1) finished = `<span class="badge badge-resolved">${finishPos + 1}${['st','nd','rd','th'][finishPos] || 'th'}</span>`;
        }
        return `<tr>
          <td>슬롯 ${i}</td>
          <td style="font-weight:600">${escapeHtml(p.name)}</td>
          <td>${teamLabel}</td>
          <td>${statusBadges.join(' ')}</td>
          <td style="font-weight:700;font-size:16px">${cardCount}</td>
          <td>${tichu || '-'}</td>
          <td>${finished || '-'}</td>
        </tr>`;
      }
      if (isMightyGame) {
        let cardCount = '-';
        let bidText = '-';
        let trickPointText = '-';
        if (game) {
          const hand = game.hands[p.id];
          const bid = game.bids ? game.bids[p.id] : null;
          const trickCount = Array.isArray(game.tricks) ? game.tricks.filter(t => t.winner === p.id).length : 0;
          const pointCount = Array.isArray(game.pointCards?.[p.id]) ? game.pointCards[p.id].length : 0;
          cardCount = hand ? hand.length : 0;
          if (bid === 'pass') bidText = '<span class="badge" style="background:#f5f5f5;color:#888">패스</span>';
          else if (bid && typeof bid === 'object') bidText = `<span class="badge" style="background:#e3f2fd;color:#1565c0">${bid.points} ${mightySuitLabel(bid.suit)}</span>`;
          if (game.declarer === p.id) statusBadges.push('<span class="badge" style="background:#fff3e0;color:#e65100">주공</span>');
          if (game.friendRevealed && game.partner === p.id) statusBadges.push('<span class="badge" style="background:#e8f5e9;color:#2e7d32">프렌드</span>');
          trickPointText = `${trickCount}T / ${pointCount}P`;
        }
        return `<tr>
          <td>슬롯 ${i}</td>
          <td style="font-weight:600">${escapeHtml(p.name)}</td>
          <td>${statusBadges.join(' ') || '-'}</td>
          <td style="font-weight:700;font-size:16px">${cardCount}</td>
          <td>${bidText}</td>
          <td>${trickPointText}</td>
        </tr>`;
      }
      // SK / Love Letter
      return `<tr>
        <td>슬롯 ${i}</td>
        <td style="font-weight:600">${escapeHtml(p.name)}</td>
        <td>${statusBadges.join(' ')}</td>
        <td>-</td>
        <td>-</td>
      </tr>`;
    }).join('');

    // Spectators
    const specHtml = roomState.spectators.length > 0
      ? roomState.spectators.map(s => escapeHtml(s.nickname)).join(', ')
      : '<span style="color:#999">없음</span>';

    // Game state details
    let gameHtml = '';
    if (game) {
      const phase = game.state;
      const round = game.round;
      const currentPlayerName = game.currentPlayer ? (game.playerNames[game.currentPlayer] || game.currentPlayer) : '-';

      // Phase badge
      const phaseColors = {
        'waiting': 'badge-pending',
        'bidding': 'badge-pending',
        'kitty_exchange': 'badge-suggestion',
        'dealing_first_8': 'badge-pending',
        'large_tichu_phase': 'badge-pending',
        'dealing_remaining_6': 'badge-pending',
        'card_exchange': 'badge-suggestion',
        'playing': 'badge-resolved',
        'round_end': 'badge-reviewed',
        'game_end': 'badge-bug',
      };
      const phaseBadge = `<span class="badge ${phaseColors[phase] || 'badge-other'}">${phase}</span>`;

      if (isMightyGame) {
        let trickHtml = '';
        if (game.currentTrick.length > 0) {
          trickHtml = `<div class="table-wrap"><table>
            <tr><th>플레이어</th><th>카드</th></tr>
            ${game.currentTrick.map(t => `<tr>
              <td style="font-weight:600">${escapeHtml(game.playerNames[t.pid] || t.pid)}</td>
              <td>${renderAdminCardChip(t.cardId)}</td>
            </tr>`).join('')}
          </table></div>`;
        } else {
          trickHtml = '<div style="color:#999;font-size:13px">테이블에 카드 없음</div>';
        }

        let handsHtml = '';
        if (game.hands) {
          const handRows = game.playerIds.map(pid => {
            const hand = game.hands[pid] || [];
            const cardDisplay = hand.length > 0
              ? hand.map(renderAdminCardChip).join(' ')
              : '<span style="color:#999">비어있음</span>';
            return `<tr>
              <td style="font-weight:600;white-space:nowrap">${escapeHtml(game.playerNames[pid])}</td>
              <td>${cardDisplay}</td>
            </tr>`;
          }).join('');
          handsHtml = `<div class="table-wrap"><table>
            <tr><th style="width:100px">플레이어</th><th>카드</th></tr>
            ${handRows}
          </table></div>`;
        }

        const scoreRows = game.playerIds.map(pid => {
          const score = game.scores?.[pid] ?? 0;
          const trickCount = Array.isArray(game.tricks) ? game.tricks.filter(t => t.winner === pid).length : 0;
          const pointCount = Array.isArray(game.pointCards?.[pid]) ? game.pointCards[pid].length : 0;
          return `<tr>
            <td style="font-weight:600">${escapeHtml(game.playerNames[pid])}</td>
            <td style="font-weight:700">${score}</td>
            <td>${trickCount}</td>
            <td>${pointCount}</td>
          </tr>`;
        }).join('');
        const scoreHtml = `<div class="table-wrap"><table>
          <tr><th>플레이어</th><th>누적 점수</th><th>트릭</th><th>포인트 카드</th></tr>
          ${scoreRows}
        </table></div>`;

        let roundResultHtml = '<div style="color:#999;font-size:13px">아직 완료된 라운드 없음</div>';
        if (game.roundResult) {
          roundResultHtml = `<div class="table-wrap"><table>
            <tr><th>플레이어</th><th>라운드 점수</th></tr>
            ${game.playerIds.map(pid => `<tr>
              <td style="font-weight:600">${escapeHtml(game.playerNames[pid])}</td>
              <td>${game.roundResult.scores?.[pid] ?? 0}</td>
            </tr>`).join('')}
          </table></div>
          <div style="margin-top:12px;font-size:13px;color:#555">
            <strong>결과:</strong>
            ${game.roundResult.success ? '주공 성공' : '주공 실패'}
            <span style="margin-left:10px"><strong>주공 팀 포인트:</strong> ${game.roundResult.declarerPoints ?? 0}</span>
          </div>`;
        }

        let specialHtml = '';
        specialHtml += `<div style="margin-bottom:8px"><strong>트럼프:</strong> ${game.trumpSuit ? `<span class="badge" style="background:#fff3e0;color:#e65100">${mightySuitLabel(game.trumpSuit)}</span>` : '<span style="color:#999">미정</span>'}</div>`;
        specialHtml += `<div style="margin-bottom:8px"><strong>현재 비드:</strong> ${game.currentBid?.bidder ? `<span class="badge" style="background:#e3f2fd;color:#1565c0">${game.currentBid.points} ${mightySuitLabel(game.currentBid.suit)}</span> <span style="font-size:12px;color:#666">${escapeHtml(game.playerNames[game.currentBid.bidder] || game.currentBid.bidder)}</span>` : '<span style="color:#999">없음</span>'}</div>`;
        specialHtml += `<div style="margin-bottom:8px"><strong>주공:</strong> ${game.declarer ? escapeHtml(game.playerNames[game.declarer] || game.declarer) : '<span style="color:#999">미정</span>'}</div>`;
        specialHtml += `<div style="margin-bottom:8px"><strong>프렌드 카드:</strong> ${game.friendCard ? renderAdminCardChip(game.friendCard) : '<span class="badge" style="background:#f5f5f5;color:#888">솔로/미선택</span>'}</div>`;
        if (game.friendRevealed) {
          specialHtml += `<div style="margin-bottom:8px"><strong>프렌드 공개:</strong> <span class="badge" style="background:#e8f5e9;color:#2e7d32">${escapeHtml(game.playerNames[game.partner] || game.partner)}</span></div>`;
        }
        if (Array.isArray(game.discarded) && game.discarded.length > 0) {
          specialHtml += `<div style="margin-bottom:8px"><strong>버린 카드:</strong> ${game.discarded.map(renderAdminCardChip).join(' ')}</div>`;
        }

        gameHtml = `
          <div class="stats-grid" style="grid-template-columns:repeat(auto-fit, minmax(130px, 1fr));margin-bottom:20px">
            <div class="stat-card" style="border-left:4px solid #1565c0"><div class="label">단계</div><div style="margin-top:4px">${phaseBadge}</div></div>
            <div class="stat-card" style="border-left:4px solid #ff9800"><div class="label">라운드</div><div class="value orange">${round}</div></div>
            <div class="stat-card" style="border-left:4px solid #4caf50"><div class="label">현재 턴</div><div style="font-weight:600;font-size:16px;margin-top:4px">${escapeHtml(currentPlayerName)}</div></div>
            <div class="stat-card" style="border-left:4px solid #7b1fa2"><div class="label">트럼프</div><div style="font-weight:700;font-size:18px;margin-top:4px">${escapeHtml(mightySuitLabel(game.trumpSuit))}</div></div>
            <div class="stat-card" style="border-left:4px solid #455a64"><div class="label">주공</div><div style="font-weight:600;font-size:16px;margin-top:4px">${escapeHtml(game.declarer ? (game.playerNames[game.declarer] || game.declarer) : '-')}</div></div>
          </div>

          <div class="card">
            <h3>활성 상태</h3>
            ${specialHtml}
          </div>

          <div class="card">
            <h3>현재 트릭</h3>
            ${trickHtml}
          </div>

          <div class="card">
            <h3>플레이어 핸드</h3>
            ${handsHtml}
          </div>

          <div class="grid-2col">
            <div class="card">
              <h3>점수판</h3>
              ${scoreHtml}
            </div>
            <div class="card">
              <h3>라운드 결과</h3>
              ${roundResultHtml}
            </div>
          </div>
        `;
      } else {
        // Current trick
        let trickHtml = '';
        if (game.currentTrick.length > 0) {
          trickHtml = `<div class="table-wrap"><table>
            <tr><th>플레이어</th><th>카드</th><th>조합</th><th>값</th></tr>
            ${game.currentTrick.map(t => `<tr>
              <td style="font-weight:600">${escapeHtml(game.playerNames[t.playerId])}</td>
              <td><code style="background:#f0f0f0;padding:2px 6px;border-radius:4px;font-size:12px">${t.cards.join(', ')}</code></td>
              <td><span class="badge badge-reviewed">${t.combo.type}</span></td>
              <td style="font-weight:700">${t.combo.value}</td>
            </tr>`).join('')}
          </table></div>`;
        } else {
          trickHtml = '<div style="color:#999;font-size:13px">테이블에 카드 없음</div>';
        }

        // Trick piles summary (points collected per player)
        let trickPilesHtml = '';
        if (game.trickPiles) {
          const pileRows = game.playerIds.map(pid => {
            const cards = game.trickPiles[pid] || [];
            const pts = cards.reduce((s, c) => {
              const rank = c.startsWith('special_') ? c.split('_')[1] : c.split('_')[1];
              if (rank === '5') return s + 5;
              if (rank === '10' || rank === 'K') return s + 10;
              if (c === 'special_dragon') return s + 25;
              if (c === 'special_phoenix') return s - 25;
              return s;
            }, 0);
            return `<tr>
              <td style="font-weight:600">${escapeHtml(game.playerNames[pid])}</td>
              <td>${cards.length}</td>
              <td style="font-weight:700;color:${pts >= 0 ? '#4caf50' : '#e53935'}">${pts}</td>
            </tr>`;
          }).join('');
          trickPilesHtml = `<div class="table-wrap"><table>
            <tr><th>플레이어</th><th>획득 카드</th><th>점수</th></tr>
            ${pileRows}
          </table></div>`;
        }

        // Hands (card list per player)
        let handsHtml = '';
        if (game.hands) {
          const handRows = game.playerIds.map(pid => {
            const hand = game.hands[pid] || [];
            const cardDisplay = hand.length > 0
              ? hand.map(c => {
                  let style = 'background:#f0f0f0;padding:2px 6px;border-radius:4px;font-size:11px;margin:1px;display:inline-block;';
                  if (c.startsWith('special_')) style += 'background:#fff3e0;color:#e65100;font-weight:600;';
                  else if (c.endsWith('_A') || c.endsWith('_K')) style += 'font-weight:600;';
                  return `<code style="${style}">${c}</code>`;
                }).join(' ')
              : '<span style="color:#999">비어있음</span>';
            return `<tr>
              <td style="font-weight:600;white-space:nowrap">${escapeHtml(game.playerNames[pid])}</td>
              <td>${cardDisplay}</td>
            </tr>`;
          }).join('');
          handsHtml = `<div class="table-wrap"><table>
            <tr><th style="width:100px">플레이어</th><th>카드</th></tr>
            ${handRows}
          </table></div>`;
        }

        // Score history
        let scoreHistoryHtml = '';
        if (game.scoreHistory && game.scoreHistory.length > 0) {
          scoreHistoryHtml = `<div class="table-wrap"><table>
            <tr><th>라운드</th><th>팀 A</th><th>팀 B</th></tr>
            ${game.scoreHistory.map(s => `<tr>
              <td>R${s.round}</td>
              <td style="font-weight:600;color:${s.teamA > 0 ? '#4caf50' : s.teamA < 0 ? '#e53935' : '#333'}">${s.teamA > 0 ? '+' : ''}${s.teamA}</td>
              <td style="font-weight:600;color:${s.teamB > 0 ? '#4caf50' : s.teamB < 0 ? '#e53935' : '#333'}">${s.teamB > 0 ? '+' : ''}${s.teamB}</td>
            </tr>`).join('')}
            <tr style="border-top:2px solid #333;font-weight:700">
              <td>Total</td>
              <td style="color:#1565c0;font-size:16px">${game.totalScores.teamA}</td>
              <td style="color:#c62828;font-size:16px">${game.totalScores.teamB}</td>
            </tr>
          </table></div>`;
        }

        // Special states
        let specialHtml = '';
        if (game.callRank) specialHtml += `<div style="margin-bottom:8px"><strong>소원 활성:</strong> <span class="badge badge-pending">${game.callRank}</span></div>`;
        if (game.dragonPending) specialHtml += `<div style="margin-bottom:8px"><strong>용 처리 대기:</strong> <span class="badge" style="background:#ffebee;color:#c62828">${escapeHtml(game.playerNames[game.dragonDecider] || '?')} 넘겨야 함</span></div>`;
        if (game.passCount > 0) specialHtml += `<div style="margin-bottom:8px"><strong>패스 횟수:</strong> ${game.passCount}</div>`;

        gameHtml = `
          <div class="stats-grid" style="grid-template-columns:repeat(auto-fit, minmax(130px, 1fr));margin-bottom:20px">
            <div class="stat-card" style="border-left:4px solid #6c63ff"><div class="label">단계</div><div style="margin-top:4px">${phaseBadge}</div></div>
            <div class="stat-card" style="border-left:4px solid #ff9800"><div class="label">라운드</div><div class="value orange">${round}</div></div>
            <div class="stat-card" style="border-left:4px solid #4caf50"><div class="label">현재 턴</div><div style="font-weight:600;font-size:16px;margin-top:4px">${escapeHtml(currentPlayerName)}</div></div>
            <div class="stat-card" style="border-left:4px solid #1565c0"><div class="label">Team A</div><div class="value" style="color:#1565c0">${game.totalScores.teamA}</div></div>
            <div class="stat-card" style="border-left:4px solid #c62828"><div class="label">Team B</div><div class="value" style="color:#c62828">${game.totalScores.teamB}</div></div>
          </div>

          ${specialHtml ? `<div class="card"><h3>활성 상태</h3>${specialHtml}</div>` : ''}

          <div class="card">
            <h3>현재 트릭</h3>
            ${trickHtml}
          </div>

          <div class="card">
            <h3>플레이어 핸드</h3>
            ${handsHtml}
          </div>

          <div class="grid-2col">
            <div class="card">
              <h3>트릭 포인트</h3>
              ${trickPilesHtml}
            </div>
            <div class="card">
              <h3>점수 기록</h3>
              ${scoreHistoryHtml || '<div style="color:#999;font-size:13px">아직 완료된 라운드 없음</div>'}
            </div>
          </div>
        `;
      }
    } else {
      gameHtml = '<div class="card"><div class="empty">진행 중인 게임 없음</div></div>';
    }

    // Chat history
    let chatHtml = '';
    const chatHistory = room.getChatHistory();
    if (chatHistory.length > 0) {
      chatHtml = `<div class="card">
        <h3>채팅 로그 <span style="font-size:13px;color:#888;font-weight:400">(${chatHistory.length})</span></h3>
        <div class="chat-log">
          ${chatHistory.map(m => `<div class="chat-msg">
            <span class="sender">${escapeHtml(m.sender)}</span>
            <span style="color:#aaa;font-size:11px;margin-left:6px">${new Date(m.timestamp).toLocaleTimeString('ko-KR', { timeZone: 'Asia/Seoul' })}</span>
            <div class="text">${escapeHtml(m.message)}</div>
          </div>`).join('')}
        </div>
      </div>`;
    }

    const content = `
      <h1 class="page-title">
        <a href="/tc-backstage/" style="color:#888;text-decoration:none;font-size:14px">대시보드</a>
        <span style="color:#ccc;margin:0 8px">/</span>
        방: ${escapeHtml(roomState.name)}
      </h1>

      <div class="card">
        <div class="detail-grid" style="grid-template-columns:120px 1fr">
          <div class="label">방 ID</div><div class="value"><code>${escapeHtml(roomId)}</code></div>
          <div class="label">방 이름</div><div class="value" style="font-weight:600">${escapeHtml(roomState.name)}</div>
          <div class="label">방장</div><div class="value">${escapeHtml(roomState.players.find(p => p && p.isHost)?.name || '-')}</div>
          <div class="label">게임</div><div class="value">${gameTypeBadge(room.gameType)}</div>
          <div class="label">유형</div><div class="value">${roomState.isRanked ? '<span class="badge" style="background:#fff3e0;color:#e65100">랭크</span>' : '일반'}${roomState.isPrivate ? ' <span class="badge" style="background:#ffebee;color:#c62828">비공개</span>' : ''}</div>
          <div class="label">턴 제한</div><div class="value">${roomState.turnTimeLimit}초</div>
          <div class="label">관전자</div><div class="value">${specHtml}</div>
        </div>
      </div>

      <div class="card">
        <h3>플레이어</h3>
        <div class="table-wrap"><table>
          ${isTichuGame
            ? '<tr><th>슬롯</th><th>이름</th><th>팀</th><th>상태</th><th>카드</th><th>티츄</th><th>완료</th></tr>'
            : isMightyGame
              ? '<tr><th>슬롯</th><th>이름</th><th>상태</th><th>카드</th><th>비드</th><th>트릭/포인트</th></tr>'
            : '<tr><th>슬롯</th><th>이름</th><th>상태</th><th>카드</th><th>완료</th></tr>'}
          ${playersHtml}
        </table></div>
      </div>

      ${gameHtml}
      ${chatHtml}

      <div style="text-align:center;margin-top:20px">
        <a href="/tc-backstage/rooms/${encodeURIComponent(roomId)}" class="btn btn-secondary" style="margin-right:8px">새로고침</a>
        <a href="/tc-backstage/" class="btn btn-secondary" style="margin-right:8px">대시보드로</a>
        <form method="POST" action="/tc-backstage/rooms/${encodeURIComponent(roomId)}/delete"
              onsubmit="return confirm('이 방을 강제로 닫습니다. 방에 있는 모든 유저와 관전자는 대기실로 이동됩니다.${game ? '\\n⚠️ 진행 중인 게임이 종료됩니다.' : ''}\\n계속할까요?')"
              style="display:inline">
          <button type="submit" class="btn btn-danger">방 강제 닫기</button>
        </form>
      </div>
    `;
    return html(res, layout(`Room: ${escapeHtml(room.name)}`, content, 'home'));
  }

  // Force-close (delete) a room
  const roomDeleteMatch = pathname.match(/^\/tc-backstage\/rooms\/([^/]+)\/delete$/);
  if (roomDeleteMatch && method === 'POST') {
    const roomId = decodeURIComponent(roomDeleteMatch[1]);
    if (!lobby || typeof closeRoom !== 'function') {
      return html(res, layout('방', '<div class="empty">로비를 사용할 수 없습니다</div>'), 500);
    }
    const room = lobby.getRoom(roomId);
    if (!room) return redirect(res, '/tc-backstage/');
    // Notifies all players/spectators with room_closed (client returns to lobby),
    // clears timers, ends any in-progress game, and removes the room from the lobby.
    closeRoom(roomId);
    // Push updated room list to everyone in the lobby so the closed room disappears.
    if (typeof broadcastRoomList === 'function') broadcastRoomList();
    console.log(`[ADMIN] Room force-closed: ${roomId} (by ${sessionInfo.session.username})`);
    return redirect(res, '/tc-backstage/');
  }

  // Online users list
  if (pathname === '/tc-backstage/online' && method === 'GET') {
    const filter = url.searchParams.get('filter') || 'connected';
    const allRooms = lobby ? lobby.getRoomList() : [];
    let users = [];
    let title = '접속 중 유저';

    // The other three filters walk room players, which carry no device info,
    // so look it up by nickname off the live sockets. A player listed as
    // 연결 끊김 has no socket and falls through to the dash, which is right.
    const platformByNick = new Map();
    if (wss) wss.clients.forEach((c) => {
      if (c.nickname) platformByNick.set(c.nickname, c.devicePlatform || null);
    });

    if (filter === 'connected') {
      title = '접속 중 유저';
      if (wss) {
        wss.clients.forEach(ws => {
          if (ws.nickname) {
            const roomInfo = ws.roomId ? allRooms.find(r => r.id === ws.roomId) : null;
            users.push({ nickname: ws.nickname, room: roomInfo ? roomInfo.name : null, roomId: ws.roomId, status: roomInfo ? (roomInfo.gameInProgress ? '게임 중' : '대기 중') : '로비' });
          }
        });
      }
    } else if (filter === 'ingame') {
      title = '게임 중 유저';
      const gamingRoomList = allRooms.filter(r => r.gameInProgress);
      for (const r of gamingRoomList) {
        const room = lobby.getRoom(r.id);
        if (!room) continue;
        for (const p of room.players) {
          if (p && !p.isBot) users.push({ nickname: p.nickname, room: r.name, roomId: r.id, status: p.connected !== false ? '플레이 중' : '연결 끊김' });
        }
      }
    } else if (filter === 'waiting') {
      title = '대기 중 유저';
      const waitingRoomList = allRooms.filter(r => !r.gameInProgress);
      for (const r of waitingRoomList) {
        const room = lobby.getRoom(r.id);
        if (!room) continue;
        for (const p of room.players) {
          if (p && !p.isBot) users.push({ nickname: p.nickname, room: r.name, roomId: r.id, status: p.connected !== false ? '준비' : '연결 끊김' });
        }
      }
    } else if (filter === 'spectators') {
      title = '관전자';
      for (const r of allRooms) {
        const room = lobby.getRoom(r.id);
        if (!room) continue;
        for (const s of room.spectators) {
          users.push({ nickname: s.nickname, room: r.name, roomId: r.id, status: '관전 중' });
        }
      }
    }

    const filterBtns = [
      ['connected', '접속 중', '#6c63ff'],
      ['ingame', '게임 중', '#4caf50'],
      ['waiting', '대기 중', '#ff9800'],
      ['spectators', '관전자', '#42a5f5'],
    ].map(([v, l, c]) => `<a href="/tc-backstage/online?filter=${v}" class="btn" style="background:${filter === v ? c : '#f5f5f5'};color:${filter === v ? '#fff' : '#666'};font-size:13px;padding:6px 14px;border-radius:20px;text-decoration:none">${l}</a>`).join('');

    let tableHtml = '';
    if (users.length > 0) {
      tableHtml = `<div class="table-wrap"><table>
        <tr><th>닉네임</th><th>기기</th><th>방</th><th>상태</th><th></th></tr>
        ${users.map(u => `<tr>
          <td><a href="/tc-backstage/users/${encodeURIComponent(u.nickname)}" style="color:var(--orange-deep);text-decoration:none;font-weight:600">${escapeHtml(u.nickname)}</a></td>
          <td style="white-space:nowrap">${platformBadge(platformByNick.get(u.nickname))}</td>
          <td>${u.room ? `<a href="/tc-backstage/rooms/${encodeURIComponent(u.roomId)}" style="color:var(--orange-deep);text-decoration:none">${escapeHtml(u.room)}</a>` : '<span style="color:#888">-</span>'}</td>
          <td>${escapeHtml(u.status)}</td>
          <td><a href="/tc-backstage/users/${encodeURIComponent(u.nickname)}" class="btn btn-secondary" style="font-size:12px;padding:4px 10px">보기</a></td>
        </tr>`).join('')}
      </table></div>`;
    } else {
      tableHtml = '<div class="empty">해당 카테고리에 유저 없음</div>';
    }

    const content = `
      <h1 class="page-title">${title} <span style="font-size:14px;color:#888;font-weight:400">(${users.length})</span></h1>
      <div class="card">
        <div style="display:flex;gap:8px;margin-bottom:16px;flex-wrap:wrap">${filterBtns}</div>
        ${tableHtml}
      </div>
      <a href="/tc-backstage/" class="btn btn-secondary">대시보드로</a>
    `;
    return html(res, layout(title, content, 'home'));
  }

  // Admin gold adjustment
  // Full gold ledger and full match list. Split off the user detail page,
  // which now shows five of each: an account with a few hundred rows made the
  // rest of that page — memo, actions, inventory — unreachable without a long
  // scroll past history nobody opened it for.
  const goldPageMatch = pathname.match(/^\/tc-backstage\/users\/([^/]+)\/gold-history$/);
  if (goldPageMatch && method === 'GET') {
    const nickname = decodeURIComponent(goldPageMatch[1]);
    const page = Math.max(1, parseInt(url.searchParams.get('page'), 10) || 1);
    const offset = (page - 1) * PAGE_ROWS;
    // One extra row is the cheapest way to know whether a next page exists;
    // a COUNT over that UNION would cost more than the page itself.
    const ledger = await getAdminGoldHistory(nickname, PAGE_ROWS + 1, offset);
    const rows = (ledger?.history || []).slice(0, PAGE_ROWS);
    const hasMore = (ledger?.history || []).length > PAGE_ROWS;
    return html(res, layout(`골드 히스토리 · ${escapeHtml(nickname)}`, `
      ${pageHeader(`골드 히스토리 <span class="mono" style="font-size:15px;color:var(--muted)">${escapeHtml(nickname)}</span>`,
        '게임 보상·광고·상점·어드민 지급까지 골드가 움직인 기록 전부입니다.')}
      <div class="card">
        <a class="btn" href="/tc-backstage/users/${encodeURIComponent(nickname)}">← 유저 상세로</a>
      </div>
      <div class="card">
        <h3>${pageRangeLabel(page, offset, rows.length)}</h3>
        ${rows.length ? renderGoldHistoryTable(rows) : '<div class="empty">더 표시할 내역이 없습니다</div>'}
        ${pagerLinks(`/tc-backstage/users/${encodeURIComponent(nickname)}/gold-history`, page, hasMore)}
      </div>
    `, 'users'));
  }

  const dmThreadMatch = pathname.match(
    /^\/tc-backstage\/users\/([^/]+)\/dm\/([^/]+)$/,
  );
  if (dmThreadMatch && method === 'GET') {
    const nickname = decodeURIComponent(dmThreadMatch[1]);
    const partner = decodeURIComponent(dmThreadMatch[2]);
    const page = Math.max(1, parseInt(url.searchParams.get('page'), 10) || 1);
    const PER = 100;
    const thread = await getAdminDmThread(nickname, partner, PER, (page - 1) * PER);
    // Page 1 is the LATEST page — a report is about something recent, and
    // opening at message one of a long thread means scrolling to find it.
    const rows = thread.rows.map((m) => {
      const mine = m.sender_nickname === nickname;
      return `<tr>
        <td style="font-size:12px;color:#888;white-space:nowrap">${formatDate(m.created_at)}</td>
        <td style="white-space:nowrap">
          <span class="badge" style="background:${mine ? '#EDE7F6;color:#5E35B1' : '#E8F5E9;color:#2E7D32'}">
            ${escapeHtml(m.sender_nickname)}
          </span>
        </td>
        <td style="white-space:pre-wrap;word-break:break-word">${escapeHtml(m.message)}</td>
        <td style="font-size:11px;color:#aaa;white-space:nowrap">${m.read_at ? '읽음' : '안 읽음'}</td>
      </tr>`;
    }).join('');
    return html(res, layout(`대화 · ${escapeHtml(nickname)}`, `
      ${pageHeader(
        `${escapeHtml(nickname)} ↔ ${escapeHtml(partner)}`,
        '사적인 대화입니다. 신고 확인 등 필요한 경우에만 열람하세요.'
        + `<br>전체 ${formatNumber(thread.total)}건 · 최근 것이 1페이지입니다.`)}
      <div class="card">
        <a class="btn" href="/tc-backstage/users/${encodeURIComponent(nickname)}">← 유저 상세로</a>
      </div>
      <div class="card">
        <h3>${page}페이지</h3>
        ${thread.rows.length ? `<div class="table-wrap"><table>
          <tr><th>시각</th><th>보낸 사람</th><th>내용</th><th></th></tr>${rows}
        </table></div>` : '<div class="empty">표시할 대화가 없습니다</div>'}
        <div style="display:flex;gap:8px;align-items:center;margin-top:14px">
          ${page > 1
            ? `<a class="btn" href="/tc-backstage/users/${encodeURIComponent(nickname)}/dm/${encodeURIComponent(partner)}?page=${page - 1}">← 최근</a>`
            : '<span class="btn" style="opacity:.4;pointer-events:none">← 최근</span>'}
          ${thread.hasMore
            ? `<a class="btn" href="/tc-backstage/users/${encodeURIComponent(nickname)}/dm/${encodeURIComponent(partner)}?page=${page + 1}">이전 →</a>`
            : '<span class="btn" style="opacity:.4;pointer-events:none">이전 →</span>'}
        </div>
      </div>
    `, 'users'));
  }

  const purchasePageMatch = pathname.match(/^\/tc-backstage\/users\/([^/]+)\/purchases$/);
  if (purchasePageMatch && method === 'GET') {
    const nickname = decodeURIComponent(purchasePageMatch[1]);
    const page = Math.max(1, parseInt(url.searchParams.get('page'), 10) || 1);
    const offset = (page - 1) * PAGE_ROWS;
    const bought = await getAdminPurchaseHistory(nickname, PAGE_ROWS, offset);
    const rows = bought?.purchases || [];
    const sum = bought?.summary;
    return html(res, layout(`상점 구매 내역 · ${escapeHtml(nickname)}`, `
      ${pageHeader(`상점 구매 내역 <span class="mono" style="font-size:15px;color:var(--muted)">${escapeHtml(nickname)}</span>`,
        '골드로 산 것만 나옵니다. 쿠폰·어드민 지급·시즌 보상까지 지금 들고 있는 것 전부는 유저 상세의 <b>보유 아이템</b>에 있습니다.')}
      <div class="card">
        <a class="btn" href="/tc-backstage/users/${encodeURIComponent(nickname)}">← 유저 상세로</a>
      </div>
      ${sum ? summaryStrip([
        { label: '누적 구매', value: formatNumber(sum.totalPurchases), meta: '전체 기간' },
        { label: '사용한 골드', value: formatNumber(sum.totalSpent), valueColor: '#d07a16' },
        { label: '영구 / 기간제', value: `${formatNumber(sum.permanentCount)} / ${formatNumber(sum.temporaryCount)}` },
      ]) : ''}
      <div class="card">
        <h3>${pageRangeLabel(page, offset, rows.length)}</h3>
        ${rows.length ? renderPurchaseTable(rows) : '<div class="empty">더 표시할 구매가 없습니다</div>'}
        ${pagerLinks(`/tc-backstage/users/${encodeURIComponent(nickname)}/purchases`, page, bought?.hasMore === true)}
      </div>
    `, 'users'));
  }

  const matchPageMatch = pathname.match(/^\/tc-backstage\/users\/([^/]+)\/matches$/);
  if (matchPageMatch && method === 'GET') {
    const nickname = decodeURIComponent(matchPageMatch[1]);
    const page = Math.max(1, parseInt(url.searchParams.get('page'), 10) || 1);
    const offset = (page - 1) * PAGE_ROWS;
    // The paged shape of getRecentMatches — the same one the app's "더보기"
    // list uses — so it reports hasMore itself and stops at the depth cap
    // instead of paging into nothing.
    const paged = await getRecentMatches(nickname, PAGE_ROWS, { offset });
    const rows = paged?.matches || [];
    return html(res, layout(`매치 기록 · ${escapeHtml(nickname)}`, `
      ${pageHeader(`매치 기록 <span class="mono" style="font-size:15px;color:var(--muted)">${escapeHtml(nickname)}</span>`,
        `모든 게임의 경기와 중도탈주를 시간순으로 봅니다. 최대 ${MATCH_HISTORY_MAX_DEPTH}경기까지 거슬러 올라갑니다.`)}
      <div class="card">
        <a class="btn" href="/tc-backstage/users/${encodeURIComponent(nickname)}">← 유저 상세로</a>
      </div>
      <div class="card">
        <h3>${pageRangeLabel(page, offset, rows.length)}</h3>
        ${rows.length ? renderUserMatchTable(rows) : '<div class="empty">더 표시할 경기가 없습니다</div>'}
        ${pagerLinks(`/tc-backstage/users/${encodeURIComponent(nickname)}/matches`, page, paged?.hasMore === true)}
      </div>
    `, 'users'));
  }

  // Move a time-limited item's expiry. Same rule the shop uses when someone
  // re-buys a pass they already hold; see adminExtendUserItem.
  const itemExtendMatch = pathname.match(/^\/tc-backstage\/users\/([^/]+)\/items\/extend$/);
  if (itemExtendMatch && method === 'POST') {
    const nickname = decodeURIComponent(itemExtendMatch[1]);
    const body = await parseBody(req);
    const days = parseInt(body.days, 10);
    const result = await adminExtendUserItem(
      nickname,
      String(body.item_key || ''),
      days,
      sessionInfo.session.username || 'admin',
    );
    const msg = result.success
      ? `${days > 0 ? `${days}일 연장` : `${-days}일 단축`}했습니다. 새 만료: ${formatDate(result.expiresAt)} (KST)`
      : result.message || '연장하지 못했습니다.';
    return redirect(
      res,
      `/tc-backstage/users/${encodeURIComponent(nickname)}`
        + `?extended=${result.success ? 'ok' : 'fail'}&msg=${encodeURIComponent(msg)}`,
    );
  }

  const itemRevokeMatch = pathname.match(/^\/tc-backstage\/users\/([^/]+)\/items\/revoke$/);
  if (itemRevokeMatch && method === 'POST') {
    const nickname = decodeURIComponent(itemRevokeMatch[1]);
    const body = await parseBody(req);
    const result = await adminRevokeUserItem(nickname, String(body.item_key || ''), {
      refundGold: body.refund_gold === '1',
      adminActor: sessionInfo.session.username || 'admin',
    });
    const msg = result.success
      ? `${result.name || body.item_key} 회수했습니다.`
        + (result.removed > 1 ? ` (중복 ${result.removed}건)` : '')
        + (result.refunded ? ` ${formatNumber(result.refunded)}골드를 돌려줬습니다.` : '')
      : result.message || '회수하지 못했습니다.';
    return redirect(
      res,
      `/tc-backstage/users/${encodeURIComponent(nickname)}`
        + `?extended=${result.success ? 'ok' : 'fail'}&msg=${encodeURIComponent(msg)}`,
    );
  }

  const goldMatch = pathname.match(/^\/tc-backstage\/users\/([^/]+)\/gold$/);
  if (goldMatch && method === 'POST') {
    const nickname = decodeURIComponent(goldMatch[1]);
    const body = await parseBody(req);
    const amount = parseInt(body.amount);
    if (!isNaN(amount) && amount !== 0) {
      await adminAdjustGold(nickname, amount, sessionInfo.session.username || 'admin');
      // Notify the user — POSITIVE grants only. Deductions (e.g. refund
      // clawback) stay silent: a "gold removed" push would alert/upset users.
      // Mirrors the inquiry-resolution push; fire-and-forget (sendPushNotification
      // swallows its own errors, and the try/catch guards the lookup) so a push
      // problem can never undo or block the gold grant itself.
      if (amount > 0 && sendPushNotification) {
        try {
          const user = await getUserDetail(nickname);
          if (user && user.fcm_token && user.push_enabled !== false) {
            await sendPushNotification(
              user.fcm_token,
              '골드가 지급되었어요',
              `+${amount.toLocaleString()} 골드가 지급되었어요. 앱에서 확인해주세요.`,
              { event: 'gold_grant', nickname,
                actor: sessionInfo.session.username || 'admin' }
            );
          }
        } catch (e) {
          console.error('[ADMIN] gold-grant push failed:', e.message);
        }
      }
    }
    const referer = req.headers.referer || '';
    if (referer.includes('/tc-backstage/users?') || referer.endsWith('/tc-backstage/users')) {
      return redirect(res, referer);
    }
    return redirect(res, `/tc-backstage/users/${encodeURIComponent(nickname)}`);
  }

  // Admin exp adjustment (auto-recalculates level)
  const expMatch = pathname.match(/^\/tc-backstage\/users\/([^/]+)\/exp$/);
  if (expMatch && method === 'POST') {
    const nickname = decodeURIComponent(expMatch[1]);
    const body = await parseBody(req);
    const amount = parseInt(body.amount);
    if (!isNaN(amount) && amount !== 0) {
      await adminAdjustExp(nickname, amount, sessionInfo.session.username || 'admin');
    }
    const referer = req.headers.referer || '';
    if (referer.includes('/tc-backstage/users?') || referer.endsWith('/tc-backstage/users')) {
      return redirect(res, referer);
    }
    return redirect(res, `/tc-backstage/users/${encodeURIComponent(nickname)}`);
  }

  const userAdminMatch = pathname.match(/^\/tc-backstage\/users\/([^/]+)\/admin$/);
  if (userAdminMatch && method === 'POST') {
    const nickname = decodeURIComponent(userAdminMatch[1]);
    const body = await parseBody(req);
    const isAdmin = body.is_admin === '1';
    await setUserAdmin(nickname, isAdmin);
    const referer = req.headers.referer || '';
    if (referer.includes('/tc-backstage/users?') || referer.endsWith('/tc-backstage/users')) {
      return redirect(res, referer);
    }
    return redirect(res, `/tc-backstage/users/${encodeURIComponent(nickname)}`);
  }

  // ===== Notices =====
  function noticeCategoryBadge(cat) {
    const map = { release: '릴리즈', update: '업데이트', preview: '업데이트 예고', general: '공지' };
    const colorMap = { release: '#1565c0', update: '#2e7d32', preview: '#e65100', general: '#546e7a' };
    const bgMap = { release: '#e3f2fd', update: '#e8f5e9', preview: '#fff3e0', general: '#eceff1' };
    return `<span class="badge" style="background:${bgMap[cat] || bgMap.general};color:${colorMap[cat] || colorMap.general}">${map[cat] || cat}</span>`;
  }

  // 공지 제목에 쓸 수 있는 색. 커스텀 칭호와 같은 팔레트를 재사용한다 — 이미
// 가독성을 보고 고른 여덟 가지고, 두 벌을 따로 관리할 이유가 없다.
const NOTICE_TITLE_COLORS = CUSTOM_TITLE_HEX;

/// 폼에서 온 값을 그대로 믿지 않는다. 팔레트에 없는 id 는 기본색으로 떨군다.
function normalizeNoticeTitleColor(value) {
  const id = String(value || '').trim();
  if (!id) return null;
  return Object.prototype.hasOwnProperty.call(NOTICE_TITLE_COLORS, id) ? id : null;
}

function noticeStatusBadge(status) {
    if (status === 'published') return '<span class="badge" style="background:#e8f5e9;color:#2e7d32">게시중</span>';
    return '<span class="badge" style="background:#fff8e1;color:#f57f17">임시저장</span>';
  }

  function noticeFormHtml(notice = null) {
    const cat = notice?.category || 'general';
    const title = escapeHtml(notice?.title || '');
    const content = escapeHtml(notice?.content || '');
    const isPinned = notice?.is_pinned ? 'checked' : '';
    const status = notice?.status || 'draft';
    const titleColor = notice?.title_color || '';
    return `
      <div class="card">
        <div style="display:grid;gap:14px">
          <div>
            <label style="font-weight:600;display:block;margin-bottom:4px">카테고리</label>
            <select name="category" style="padding:8px 12px;border:1px solid var(--line);border-radius:8px;width:100%">
              <option value="general" ${cat === 'general' ? 'selected' : ''}>공지</option>
              <option value="release" ${cat === 'release' ? 'selected' : ''}>릴리즈</option>
              <option value="update" ${cat === 'update' ? 'selected' : ''}>업데이트</option>
              <option value="preview" ${cat === 'preview' ? 'selected' : ''}>업데이트 예고</option>
            </select>
          </div>
          <div>
            <label style="font-weight:600;display:block;margin-bottom:4px">제목</label>
            <input type="text" name="title" value="${title}" placeholder="제목 입력" style="padding:8px 12px;border:1px solid var(--line);border-radius:8px;width:100%">
          </div>
          <div>
            <label style="font-weight:600;display:block;margin-bottom:4px">제목 색</label>
            <div style="display:flex;gap:10px;align-items:center;flex-wrap:wrap">
              <label style="display:inline-flex;align-items:center;gap:5px;cursor:pointer">
                <input type="radio" name="title_color" value="" ${!titleColor ? 'checked' : ''}>
                <span style="color:#5A4038">기본</span>
              </label>
              ${Object.entries(NOTICE_TITLE_COLORS).map(([cid, hex]) => `
                <label style="display:inline-flex;align-items:center;gap:5px;cursor:pointer">
                  <input type="radio" name="title_color" value="${cid}" ${titleColor === cid ? 'checked' : ''}>
                  <span style="color:${hex};font-weight:700">가나다</span>
                </label>`).join('')}
            </div>
            <div style="font-size:12px;color:var(--muted);margin-top:4px">
              목록과 상세 화면의 제목에 함께 적용됩니다. 눈에 띄어야 하는 공지에만 쓰세요 —
              전부 색이 있으면 아무것도 도드라지지 않습니다.
            </div>
          </div>
          <div>
            <label style="font-weight:600;display:block;margin-bottom:4px">내용</label>
            <textarea name="content" rows="8" placeholder="내용 입력" style="padding:8px 12px;border:1px solid var(--line);border-radius:8px;width:100%">${content}</textarea>
          </div>
          <div>
            <label style="font-weight:600;display:block;margin-bottom:4px">쿠폰 코드 (선택)</label>
            <input type="text" name="coupon_code" value="${escapeHtml(notice?.coupon_code || '')}" placeholder="예: WELCOME2026 — 비워두면 쿠폰 없는 공지" style="padding:8px 12px;border:1px solid var(--line);border-radius:8px;width:100%;text-transform:uppercase">
            <div style="font-size:12px;color:var(--muted);margin-top:4px">
              여기에 코드를 넣으면 공지 안에 등록 버튼이 함께 나옵니다.
              쿠폰은 <a href="/tc-backstage/coupons">쿠폰 관리</a>에서 먼저 만들어 두세요.
              iOS 앱에서는 이 영역이 보이지 않습니다.
            </div>
          </div>
          <div style="display:flex;gap:16px;align-items:center">
            <label><input type="checkbox" name="is_pinned" value="1" ${isPinned}> 상단 고정</label>
            <select name="status" style="padding:8px 12px;border:1px solid var(--line);border-radius:8px">
              <option value="draft" ${status === 'draft' ? 'selected' : ''}>임시저장</option>
              <option value="published" ${status === 'published' ? 'selected' : ''}>게시</option>
            </select>
          </div>
          <div><button type="submit" class="btn btn-primary">${notice ? '수정' : '등록'}</button></div>
        </div>
      </div>`;
  }

  // ===== Coupons =====
  //
  // A code handed out in a notice or on a blog. The list is the operating
  // view: how many seats are left and when it stops working are the two
  // things you check while a giveaway is running.
  if (pathname === '/tc-backstage/coupons' && method === 'GET') {
    const coupons = await listCoupons();
    const hideOnIos = (await getConfig('coupon_hide_ios')) === 'on';
    const items = await getAllShopItemsAdmin();
    const editCode = url.searchParams.get('edit');
    const editing = editCode
      ? coupons.find((c) => c.code === normalizeCouponCode(editCode))
      : null;

    const rows = coupons.map((c) => {
      const used = Number(c.redeemed_count) || 0;
      const cap = c.max_redemptions == null ? null : Number(c.max_redemptions);
      const left = cap == null ? '무제한' : `${cap - used}장 남음`;
      // The stored counter is what the cap is enforced against; the row count
      // is the truth about who got one. They should never differ — if they do,
      // say so here rather than letting the number quietly lie.
      const actual = Number(c.actual_redeemed) || 0;
      const drift = actual !== used
        ? ` <span class="badge" style="background:#ffebee;color:#c62828">기록 ${actual}건과 불일치</span>`
        : '';
      const expired = c.expires_at && new Date(c.expires_at) < new Date();
      const state = !c.is_active
        ? '<span class="badge" style="background:#f5f5f5;color:#888">중지</span>'
        : expired
          ? '<span class="badge" style="background:#f3e5f5;color:#6a1b9a">기간 종료</span>'
          : (cap != null && used >= cap)
            ? '<span class="badge" style="background:#fff3e0;color:#e65100">소진</span>'
            : '<span class="badge" style="background:#e8f5e9;color:#2e7d32">사용 가능</span>';
      const reward = c.reward_type === 'gold'
        ? `골드 ${Number(c.reward_gold || 0).toLocaleString()}`
        : `${escapeHtml(c.reward_item_key || '')}${c.reward_days ? ` (${c.reward_days}일)` : ''}`;
      return `<tr>
        <td><b>${escapeHtml(c.code)}</b></td>
        <td>${state}</td>
        <td>${reward}</td>
        <td>${used}${cap != null ? ` / ${cap}` : ''} <span style="color:#888">${left}</span>${drift}</td>
        <td style="font-size:12px;color:#888">${c.expires_at ? formatDate(c.expires_at) : '만료 없음'}</td>
        <td style="font-size:12px;color:#888">${escapeHtml(c.memo || '')}</td>
        <td>
          <a class="btn btn-secondary" href="/tc-backstage/coupons?edit=${encodeURIComponent(c.code)}">수정</a>
          <a class="btn btn-secondary" href="/tc-backstage/coupons/${encodeURIComponent(c.code)}/redemptions">등록자</a>
          <form method="POST" action="/tc-backstage/coupons/${encodeURIComponent(c.code)}/delete" style="display:inline"
                onsubmit="return confirm('${escapeHtml(c.code)} 쿠폰을 지웁니다. 이미 받은 사람의 보상은 그대로 남고, 등록 기록만 함께 사라집니다.')">
            <button class="btn" style="background:#c62828;color:#fff">삭제</button>
          </form>
        </td>
      </tr>`;
    }).join('');

    const itemOptions = items.map((i) =>
      `<option value="${escapeHtml(i.item_key)}" ${editing?.reward_item_key === i.item_key ? 'selected' : ''}>`
      + `${escapeHtml(i.name_ko || i.item_key)} (${i.is_permanent ? '영구' : (i.duration_days ? i.duration_days + '일' : '기간 미설정')})`
      + `</option>`).join('');

    const f = editing || {};
    const content = `
      ${pageHeader('쿠폰', '공지나 블로그에 뿌리는 코드. iOS 앱에서는 등록 UI가 보이지 않습니다.')}

      <div class="card" style="border-left:4px solid ${hideOnIos ? '#c62828' : '#2e7d32'}">
        <div style="display:flex;align-items:center;gap:16px;flex-wrap:wrap">
          <div style="flex:1;min-width:280px">
            <h3 style="margin:0 0 4px">iOS 심사 모드</h3>
            <div style="font-size:13px;color:var(--muted);line-height:1.6">
              켜면 <b>쿠폰이 붙은 공지가 iOS 앱에만</b> 안 내려갑니다. 웹·안드로이드는 그대로입니다
              (아이폰 사파리도 웹이라 영향 없습니다).<br>
              심사 올릴 때만 잠깐 켜두면 됩니다 — 서버 설정이라 앱 재심사 없이 바로 되돌아갑니다.
              <br>지금 상태: <b style="color:${hideOnIos ? '#c62828' : '#2e7d32'}">${hideOnIos ? '켜짐 — iOS 앱에 쿠폰 공지 안 보임' : '꺼짐 — 모든 플랫폼에 보임'}</b>
            </div>
          </div>
          <form method="POST" action="/tc-backstage/coupons/ios-hide">
            <input type="hidden" name="value" value="${hideOnIos ? 'off' : 'on'}">
            <button class="btn ${hideOnIos ? 'btn-primary' : ''}"
                    style="${hideOnIos ? '' : 'background:#c62828;color:#fff'}">
              ${hideOnIos ? '심사 모드 끄기' : '심사 모드 켜기'}
            </button>
          </form>
        </div>
      </div>

      <div class="card">
        <h3 style="margin-top:0">${editing ? `쿠폰 수정 — ${escapeHtml(editing.code)}` : '새 쿠폰'}</h3>
        <form method="POST" action="/tc-backstage/coupons">
          <div style="display:grid;gap:14px">
            <div>
              <label style="font-weight:600;display:block;margin-bottom:4px">코드</label>
              <input type="text" name="code" value="${escapeHtml(f.code || '')}" ${editing ? 'readonly' : ''}
                     placeholder="WELCOME2026" required
                     style="padding:8px 12px;border:1px solid var(--line);border-radius:8px;width:100%;text-transform:uppercase">
              <div style="font-size:12px;color:var(--muted);margin-top:4px">대소문자와 공백은 무시됩니다. 사용자가 블로그에서 보고 손으로 칩니다.</div>
            </div>
            <div>
              <label style="font-weight:600;display:block;margin-bottom:4px">보상</label>
              <select name="reward_type" id="rewardType" onchange="syncReward()" style="padding:8px 12px;border:1px solid var(--line);border-radius:8px">
                <option value="gold" ${f.reward_type !== 'item' ? 'selected' : ''}>골드</option>
                <option value="item" ${f.reward_type === 'item' ? 'selected' : ''}>아이템</option>
              </select>
            </div>
            <div id="goldRow">
              <label style="font-weight:600;display:block;margin-bottom:4px">골드 수량</label>
              <input type="number" name="reward_gold" min="1" value="${f.reward_gold || ''}"
                     style="padding:8px 12px;border:1px solid var(--line);border-radius:8px;width:100%">
            </div>
            <div id="itemRow">
              <label style="font-weight:600;display:block;margin-bottom:4px">아이템</label>
              <select name="reward_item_key" style="padding:8px 12px;border:1px solid var(--line);border-radius:8px;width:100%">
                <option value="">— 선택 —</option>
                ${itemOptions}
              </select>
              <label style="font-weight:600;display:block;margin:10px 0 4px">기간 (일) — 비우면 영구 / 상점 기본값</label>
              <input type="number" name="reward_days" min="1" value="${f.reward_days || ''}"
                     style="padding:8px 12px;border:1px solid var(--line);border-radius:8px;width:100%">
              <div style="font-size:12px;color:var(--muted);margin-top:4px">
                영구 아이템에 일수를 넣으면 <b>그 기간만 쓰는 체험</b>으로 나갑니다. 비우면 영구.
                이미 영구로 가진 사람에게는 아무 일도 일어나지 않습니다(뺏지 않음).
              </div>
            </div>
            <div>
              <label style="font-weight:600;display:block;margin-bottom:4px">최대 등록 인원 — 비우면 무제한</label>
              <input type="number" name="max_redemptions" min="1" value="${f.max_redemptions || ''}"
                     style="padding:8px 12px;border:1px solid var(--line);border-radius:8px;width:100%">
            </div>
            <div>
              <label style="font-weight:600;display:block;margin-bottom:4px">마감 일시 (KST) — 비우면 만료 없음</label>
              <input type="datetime-local" name="expires_at" value="${formatDateTimeInputKst(f.expires_at)}"
                     style="padding:8px 12px;border:1px solid var(--line);border-radius:8px">
              <div style="font-size:12px;color:var(--muted);margin-top:4px">한국 시각(KST)으로 입력하세요. UTC 로 변환해 저장합니다.</div>
            </div>
            <div>
              <label style="font-weight:600;display:block;margin-bottom:4px">메모 (운영용, 사용자에게 안 보임)</label>
              <input type="text" name="memo" value="${escapeHtml(f.memo || '')}"
                     style="padding:8px 12px;border:1px solid var(--line);border-radius:8px;width:100%">
            </div>
            <label><input type="checkbox" name="is_active" value="1" ${f.code == null || f.is_active ? 'checked' : ''}> 사용 가능</label>
            <div>
              <button type="submit" class="btn btn-primary">${editing ? '수정' : '만들기'}</button>
              ${editing ? '<a href="/tc-backstage/coupons" class="btn btn-secondary">취소</a>' : ''}
            </div>
          </div>
        </form>
      </div>

      <div class="card">
        ${coupons.length === 0 ? '<div class="empty">아직 쿠폰이 없습니다</div>' : `
        <div class="table-responsive"><table>
          <tr><th>코드</th><th>상태</th><th>보상</th><th>등록</th><th>마감</th><th>메모</th><th></th></tr>
          ${rows}
        </table></div>`}
      </div>

      <script>
        function syncReward() {
          var isItem = document.getElementById('rewardType').value === 'item';
          document.getElementById('goldRow').style.display = isItem ? 'none' : '';
          document.getElementById('itemRow').style.display = isItem ? '' : 'none';
        }
        syncReward();
      </script>
    `;
    return html(res, layout('쿠폰', content, 'coupons'));
  }

  if (pathname === '/tc-backstage/coupons' && method === 'POST') {
    const body = await parseBody(req);
    // A gold coupon with a blank amount saves happily and then pays nothing,
    // which nobody notices until a player redeems the code off a blog post and
    // gets zero gold. Refuse it here rather than issue a dud.
    if (body.reward_type !== 'item' && !(Number(body.reward_gold) > 0)) {
      return html(res, layout('쿠폰', `
        ${pageHeader('쿠폰', '')}
        <div class="card">
          <h3 style="margin:0 0 8px">저장하지 않았습니다</h3>
          <p style="color:var(--muted);line-height:1.7">
            골드 쿠폰인데 지급할 골드가 비어 있거나 0입니다.
            이대로 발급하면 코드는 정상적으로 등록되는데 아무것도 지급되지 않습니다.<br>
            뒤로 가서 골드 수량을 채워주세요.
          </p>
          <a class="btn" href="/tc-backstage/coupons">쿠폰 목록으로</a>
        </div>
      `, '/tc-backstage/coupons'));
    }
    await upsertCoupon({
      code: body.code,
      rewardType: body.reward_type,
      rewardGold: body.reward_gold,
      rewardItemKey: body.reward_item_key,
      rewardDays: body.reward_days,
      maxRedemptions: body.max_redemptions,
      // The field is KST wall-clock by contract; converted here so it does not
      // depend on what timezone this process happens to run in.
      expiresAt: parseKstDateTimeInput(body.expires_at),
      isActive: body.is_active === '1',
      memo: body.memo,
    }, sessionInfo.session.username || 'admin');
    return redirect(res, '/tc-backstage/coupons');
  }

  if (pathname === '/tc-backstage/coupons/ios-hide' && method === 'POST') {
    const body = await parseBody(req);
    await updateConfig('coupon_hide_ios', body.value === 'on' ? 'on' : 'off');
    return redirect(res, '/tc-backstage/coupons');
  }

  const couponRedemptionsMatch = pathname.match(/^\/tc-backstage\/coupons\/([^/]+)\/redemptions$/);
  if (couponRedemptionsMatch && method === 'GET') {
    const code = decodeURIComponent(couponRedemptionsMatch[1]);
    const rows = await getCouponRedemptions(code, 300);
    const content = `
      ${pageHeader(`${escapeHtml(code)} 등록자`, `${rows.length}명`)}
      <div class="card">
        ${rows.length === 0 ? '<div class="empty">아직 아무도 등록하지 않았습니다</div>' : `
        <div class="table-responsive"><table>
          <tr><th>닉네임</th><th>받은 것</th><th>시각</th></tr>
          ${rows.map((r) => `<tr>
            <td>${escapeHtml(r.nickname)}</td>
            <td style="font-size:12px;color:#888">${escapeHtml(r.reward_summary || '')}</td>
            <td style="font-size:12px;color:#888">${formatDate(r.redeemed_at)}</td>
          </tr>`).join('')}
        </table></div>`}
      </div>
      <a href="/tc-backstage/coupons" class="btn btn-secondary" style="margin-top:12px">목록으로</a>
    `;
    return html(res, layout('쿠폰 등록자', content, 'coupons'));
  }

  const couponDeleteMatch = pathname.match(/^\/tc-backstage\/coupons\/([^/]+)\/delete$/);
  if (couponDeleteMatch && method === 'POST') {
    await deleteCoupon(decodeURIComponent(couponDeleteMatch[1]));
    return redirect(res, '/tc-backstage/coupons');
  }

  if (pathname === '/tc-backstage/notices' && method === 'GET') {
    const page = parseInt(url.searchParams.get('page') || '1');
    const data = await getNotices(page, 20);
    const publishedCount = data.rows.filter(r => r.status === 'published').length;
    const draftCount = data.rows.filter(r => r.status === 'draft').length;
    const pinnedCount = data.rows.filter(r => r.is_pinned).length;

    let tableContent = '';
    if (data.rows.length > 0) {
      tableContent = `<div class="table-wrap"><table>
        <tr><th>ID</th><th>카테고리</th><th>제목</th><th>상태</th><th>고정</th><th>날짜</th><th></th></tr>
        ${data.rows.map(r => `<tr>
          <td>${r.id}</td>
          <td>${noticeCategoryBadge(r.category)}</td>
          <td>${escapeHtml(r.title)}</td>
          <td>${noticeStatusBadge(r.status)}</td>
          <td>${r.is_pinned ? '📌' : ''}</td>
          <td>${formatDate(r.published_at || r.created_at)}</td>
          <td>
            <a href="/tc-backstage/notices/${r.id}/edit" class="btn btn-secondary">수정</a>
            <form method="POST" action="/tc-backstage/notices/${r.id}/delete" style="display:inline" onsubmit="return confirm('삭제하시겠습니까?')">
              <button type="submit" class="btn" style="background:#ffebee;color:#c62828">삭제</button>
            </form>
          </td>
        </tr>`).join('')}
      </table></div>
      ${pagination(data.page, data.total, data.limit, '/tc-backstage/notices')}`;
    } else {
      tableContent = '<div class="empty">공지사항 없음</div>';
    }

    const content = `
      ${pageHeader('공지사항', '앱 내 공지사항을 관리합니다. 게시 상태인 공지만 앱에 노출됩니다.', '<a href="/tc-backstage/notices/new" class="btn btn-primary">새 공지 작성</a>')}
      ${summaryStrip([
        { label: '전체', value: formatNumber(data.total) },
        { label: '게시중', value: formatNumber(publishedCount), valueColor: '#2e7d32' },
        { label: '임시저장', value: formatNumber(draftCount), valueColor: '#f57f17' },
        { label: '고정', value: formatNumber(pinnedCount) }
      ])}
      <div class="card">${tableContent}</div>
    `;
    return html(res, layout('공지사항', content, 'notices'));
  }

  // New notice form
  if (pathname === '/tc-backstage/notices/new' && method === 'GET') {
    const content = `
      ${pageHeader('새 공지 작성')}
      <form method="POST" action="/tc-backstage/notices/new">
        ${noticeFormHtml()}
      </form>
      <a href="/tc-backstage/notices" class="btn btn-secondary" style="margin-top:12px">목록으로</a>
    `;
    return html(res, layout('새 공지', content, 'notices'));
  }

  // Create notice
  if (pathname === '/tc-backstage/notices/new' && method === 'POST') {
    const body = await parseBody(req);
    // A notice can advertise a coupon; it must be one that exists. Otherwise
    // players see "쿠폰 있음", type the code, and get 쿠폰을 찾을 수 없습니다 —
    // and the first anyone hears of it is a complaint. A typo at write time is
    // the cheapest place to catch this.
    const noticeCoupon = normalizeCouponCode(body.coupon_code || '');
    if (noticeCoupon) {
      const exists = await getCouponByCode(noticeCoupon);
      if (!exists) {
        return redirect(res, '/tc-backstage/notices?r=fail&msg='
          + encodeURIComponent(`"${noticeCoupon}" 쿠폰이 없습니다. 쿠폰을 먼저 만들거나 코드를 확인해 주세요.`));
      }
    }
    await createNotice(body.category || 'general', body.title || '', body.content || '', body.is_pinned === '1', body.status || 'draft', noticeCoupon || null, normalizeNoticeTitleColor(body.title_color));
    return redirect(res, '/tc-backstage/notices');
  }

  // Edit notice form
  const noticeEditMatch = pathname.match(/^\/tc-backstage\/notices\/(\d+)\/edit$/);
  if (noticeEditMatch && method === 'GET') {
    const notice = await getNoticeById(parseInt(noticeEditMatch[1]));
    if (!notice) return html(res, layout('찾을 수 없음', '<div class="empty">공지를 찾을 수 없습니다</div>', 'notices'), 404);
    const content = `
      ${pageHeader('공지 수정')}
      <form method="POST" action="/tc-backstage/notices/${notice.id}/edit">
        ${noticeFormHtml(notice)}
      </form>
      <a href="/tc-backstage/notices" class="btn btn-secondary" style="margin-top:12px">목록으로</a>
    `;
    return html(res, layout('공지 수정', content, 'notices'));
  }

  // Update notice
  if (noticeEditMatch && method === 'POST') {
    const body = await parseBody(req);
    // A notice can advertise a coupon; it must be one that exists. Otherwise
    // players see "쿠폰 있음", type the code, and get 쿠폰을 찾을 수 없습니다 —
    // and the first anyone hears of it is a complaint. A typo at write time is
    // the cheapest place to catch this.
    const noticeCoupon = normalizeCouponCode(body.coupon_code || '');
    if (noticeCoupon) {
      const exists = await getCouponByCode(noticeCoupon);
      if (!exists) {
        return redirect(res, '/tc-backstage/notices?r=fail&msg='
          + encodeURIComponent(`"${noticeCoupon}" 쿠폰이 없습니다. 쿠폰을 먼저 만들거나 코드를 확인해 주세요.`));
      }
    }
    await updateNotice(parseInt(noticeEditMatch[1]), body.category || 'general', body.title || '', body.content || '', body.is_pinned === '1', body.status || 'draft', noticeCoupon || null, normalizeNoticeTitleColor(body.title_color));
    return redirect(res, '/tc-backstage/notices');
  }

  // Delete notice
  const noticeDeleteMatch = pathname.match(/^\/tc-backstage\/notices\/(\d+)\/delete$/);
  if (noticeDeleteMatch && method === 'POST') {
    await deleteNotice(parseInt(noticeDeleteMatch[1]));
    return redirect(res, '/tc-backstage/notices');
  }

  // ===== Push notifications =====
  if (pathname === '/tc-backstage/push' && method === 'GET') {
    const page = parseInt(url.searchParams.get('page')) || 1;
    const data = await getPushHistory(page, 20);
    const resultMsg = url.searchParams.get('result');
    const resultBanner = resultMsg ? `<div class="card" style="background:${resultMsg.startsWith('실패') ? '#ffebee' : '#e8f5e9'};border-left:4px solid ${resultMsg.startsWith('실패') ? '#c62828' : '#2e7d32'};margin-bottom:16px;font-weight:600">${escapeHtml(resultMsg)}</div>` : '';

    let tableContent;
    if (data.rows.length > 0) {
      tableContent = `<div class="table-wrap"><table>
        <tr><th>ID</th><th>관리자</th><th>제목</th><th>내용</th><th>대상</th><th>성공</th><th>실패</th><th>무효토큰</th><th>일시</th></tr>
        ${data.rows.map(r => {
          const filterBadge = r.target_filter === 'ios' ? '<span class="badge" style="background:#e3f2fd;color:#1565c0">iOS</span>'
            : r.target_filter === 'android' ? '<span class="badge" style="background:#e8f5e9;color:#2e7d32">Android</span>'
            : '<span class="badge" style="background:#f5f5f5;color:#333">전체</span>';
          const bodyTruncated = r.body.length > 40 ? r.body.substring(0, 40) + '...' : r.body;
          const date = new Date(r.created_at).toLocaleString('ko-KR', { timeZone: 'Asia/Seoul' });
          return `<tr>
            <td><a href="/tc-backstage/push/${r.id}">${r.id}</a></td>
            <td>${escapeHtml(r.admin_username)}</td>
            <td>${escapeHtml(r.title)}</td>
            <td style="color:#666;font-size:13px">${escapeHtml(bodyTruncated)}</td>
            <td>${filterBadge}</td>
            <td style="color:#2e7d32;font-weight:600">${r.success_count}</td>
            <td style="color:#c62828;font-weight:600">${r.fail_count}</td>
            <td style="color:#e65100;font-weight:600">${r.invalid_tokens}</td>
            <td style="font-size:12px;color:#888">${date}</td>
          </tr>`;
        }).join('')}
      </table></div>
      ${pagination(data.page, data.total, data.limit, '/tc-backstage/push')}`;
    } else {
      tableContent = '<div class="empty">발송 이력 없음</div>';
    }

    const content = `
      ${pageHeader('푸시알림', '전체 사용자에게 푸시 알림을 보내고 발송 이력을 관리합니다.')}
      ${resultBanner}
      <div class="card">
        <h3>푸시 발송</h3>
        <form method="POST" action="/tc-backstage/push/send" onsubmit="return confirm('정말 발송하시겠습니까? 대상 사용자 전체에게 푸시가 전송됩니다.')">
          <div style="margin-bottom:12px">
            <label style="font-weight:600;display:block;margin-bottom:4px">대상</label>
            <select name="targetFilter" style="padding:8px 12px;border-radius:8px;border:1px solid #ddd;font-size:14px;width:200px">
              <option value="all">전체</option>
              <option value="ios">iOS만</option>
              <option value="android">Android만</option>
            </select>
          </div>
          <div style="margin-bottom:12px">
            <label style="font-weight:600;display:block;margin-bottom:4px">제목</label>
            <input type="text" name="title" placeholder="푸시 제목" required style="width:100%;max-width:500px">
          </div>
          <div style="margin-bottom:12px">
            <label style="font-weight:600;display:block;margin-bottom:4px">내용</label>
            <textarea name="body" rows="3" placeholder="푸시 내용" required style="width:100%;max-width:500px"></textarea>
          </div>
          <button type="submit" class="btn btn-primary">발송</button>
        </form>
      </div>
      <div class="card" style="margin-top:16px">
        <h3>발송 이력</h3>
        ${tableContent}
      </div>
    `;
    return html(res, layout('푸시알림', content, 'push'));
  }

  // ── 푸시 히스토리 ────────────────────────────────────────────────────
  //
  // Everything that was ever pushed, in one list: admin broadcasts, marketing
  // campaigns, and the one-to-one notifications the server sends off the back
  // of an event. They live in three tables (each owns semantics the others do
  // not — a campaign row has to survive for its reward to be claimable), so
  // this reads a union rather than a copy. Filters do the work of keeping it
  // legible: system pushes outnumber everything else by orders of magnitude.
  if (pathname === '/tc-backstage/push-history' && method === 'GET') {
    const kind = url.searchParams.get('kind') || 'all';
    const search = (url.searchParams.get('q') || '').trim();
    const page = parseInt(url.searchParams.get('page')) || 1;
    const [data, counts] = await Promise.all([
      getUnifiedPushHistory({ kind, search, page, limit: 30 }),
      getPushHistoryCounts(),
    ]);

    const kindMeta = {
      broadcast: { label: '어드민 단체', bg: '#e3f2fd', fg: '#1565c0' },
      marketing: { label: '마케팅', bg: '#f3e5f5', fg: '#6a1b9a' },
      direct: { label: '어드민 개별', bg: '#fff3e0', fg: '#e65100' },
      system: { label: '시스템', bg: '#eceff1', fg: '#455a64' },
    };
    const eventLabels = {
      friend_request: '친구 요청', inquiry_reply: '문의 답변',
      gold_grant: '골드 지급', bank_deposit: '입금 확인', direct: '개별 발송',
    };
    const qs = (over = {}) => {
      const params = new URLSearchParams();
      const k = over.kind !== undefined ? over.kind : kind;
      if (k && k !== 'all') params.set('kind', k);
      if (search) params.set('q', search);
      return params.toString() ? `?${params}` : '';
    };
    const chip = (value, label, n) => `
      <a href="/tc-backstage/push-history${qs({ kind: value })}"
         class="btn ${kind === value ? 'btn-primary' : 'btn-secondary'}"
         style="padding:6px 13px;font-size:13px">${label}${n !== undefined ? ` <b>${formatNumber(n)}</b>` : ''}</a>`;

    const rowsHtml = data.rows.map((r) => {
      const meta = kindMeta[r.kind] || kindMeta.system;
      const isOneToOne = r.kind === 'system' || r.kind === 'direct';
      const target = isOneToOne
        ? `<a href="/tc-backstage/users/${encodeURIComponent(r.nickname || '')}">${escapeHtml(r.nickname || '-')}</a>`
        : (r.target === 'ios' ? 'iOS' : r.target === 'android' ? 'Android' : '전체');
      // One-to-one rows have no useful "of how many" — sent is 1 or 0, and the
      // interesting bit is whether it landed at all.
      const delivery = isOneToOne
        ? (r.sent ? '<span class="badge" style="background:#e8f5e9;color:#2e7d32">전송</span>'
                  : '<span class="badge" style="background:#ffebee;color:#c62828">실패</span>')
        : `<b style="color:#2e7d32">${formatNumber(r.sent)}</b>`
          + (r.failed ? ` <span style="color:#c62828;font-size:12px">/ 실패 ${formatNumber(r.failed)}</span>` : '');
      const openRate = !isOneToOne && r.sent > 0
        ? ` <span class="muted" style="font-size:11.5px">(${Math.round((r.opened / r.sent) * 100)}%)</span>`
        : '';
      const detailHref = r.kind === 'broadcast' ? `/tc-backstage/push/${r.id}`
        : r.kind === 'marketing' ? `/tc-backstage/campaigns/${r.id}` : null;
      const bodyShort = (r.body || '').length > 60 ? `${(r.body || '').slice(0, 60)}…` : (r.body || '');
      return `<tr>
        <td style="white-space:nowrap"><span class="badge" style="background:${meta.bg};color:${meta.fg}">${meta.label}</span></td>
        <td>
          <div style="font-weight:700">${escapeHtml(r.title || '(제목 없음)')}</div>
          <div class="muted" style="font-size:12px">${escapeHtml(bodyShort)}</div>
          ${r.event && eventLabels[r.event] ? `<div class="muted" style="font-size:11px">${eventLabels[r.event]}</div>` : ''}
        </td>
        <td style="font-size:12.5px">${target}</td>
        <td>${delivery}</td>
        <td>${isOneToOne
          ? (r.opened ? '<span class="badge" style="background:#e1f5fe;color:#0277bd">열람</span>' : '<span class="muted">-</span>')
          : `${formatNumber(r.opened)}${openRate}`}</td>
        <td>${r.claimed !== null && r.claimed !== undefined ? formatNumber(r.claimed) : '<span class="muted">-</span>'}</td>
        <td style="font-size:12px;color:#888">${escapeHtml(r.actor || '-')}</td>
        <td style="font-size:12px;color:#888;white-space:nowrap">${formatDate(r.created_at)}</td>
        <td>${detailHref ? `<a class="btn btn-secondary" style="font-size:12px;padding:4px 10px" href="${detailHref}">상세</a>` : ''}</td>
      </tr>`;
    }).join('');

    const content = `
      ${pageHeader('푸시 히스토리',
        `유저에게 나간 모든 알림입니다 — 어드민 단체 발송, 마케팅 캠페인, 그리고 친구 요청·문의 답변처럼 서버가 자동으로 보내는 개별 알림까지.
         <b>열람</b>은 알림을 눌러서 앱을 연 사람 수이고, 앱이 이 기능을 담은 버전부터 집계됩니다.
         개별 알림과 단체 발송의 수신자 기록은 ${PUSH_LOG_RETENTION_DAYS}일 뒤 정리되며, 위의 요약 수치는 남습니다.`)}
      <div class="card">
        <div style="display:flex;gap:7px;flex-wrap:wrap;align-items:center">
          ${chip('all', '전체', counts.all)}
          ${chip('broadcast', '어드민 단체', counts.broadcast)}
          ${chip('marketing', '마케팅', counts.marketing)}
          ${chip('direct', '어드민 개별', counts.direct)}
          ${chip('system', '시스템', counts.system)}
          <form method="GET" action="/tc-backstage/push-history" style="margin-left:auto;display:flex;gap:6px">
            ${kind !== 'all' ? `<input type="hidden" name="kind" value="${escapeHtml(kind)}">` : ''}
            <input type="text" name="q" value="${escapeHtml(search)}" placeholder="제목·내용·닉네임"
                   style="padding:6px 11px;border:1px solid var(--line);border-radius:8px;font-size:13px;width:200px">
            <button class="btn btn-secondary" style="padding:6px 13px;font-size:13px">검색</button>
          </form>
        </div>
      </div>
      <div class="card" style="margin-top:14px">
        ${data.rows.length ? `
          <div class="table-wrap"><table>
            <tr><th>종류</th><th>내용</th><th>대상</th><th>발송</th><th>열람</th><th>수령</th><th>보낸이</th><th>일시</th><th></th></tr>
            ${rowsHtml}
          </table></div>
          ${pagination(data.page, data.total, data.limit, `/tc-backstage/push-history${qs()}`)}
        ` : `<div class="empty">${escapeHtml(data.message || '해당하는 발송 기록이 없습니다')}</div>`}
      </div>
    `;
    return html(res, layout('푸시 히스토리', content, 'push-history'));
  }

  // Send broadcast push
  if (pathname === '/tc-backstage/push/send' && method === 'POST') {
    const sessionData = getSessionFromCookie(req);
    const adminUsername = sessionData?.session?.username || 'unknown';
    const body = await parseBody(req);
    const title = (body.title || '').trim();
    const pushBody = (body.body || '').trim();
    const targetFilter = body.targetFilter || 'all';

    if (!title || !pushBody) {
      return redirect(res, '/tc-backstage/push?result=' + encodeURIComponent('실패: 제목과 내용을 입력해주세요'));
    }

    const tokenRows = await getBroadcastFcmTokens(targetFilter);
    if (tokenRows.length === 0) {
      return redirect(res, '/tc-backstage/push?result=' + encodeURIComponent('실패: 발송 대상이 없습니다'));
    }

    // The history row goes in FIRST, empty, because its id has to ride along in
    // the notification's data payload — that id is what comes back when someone
    // taps, and there is no second chance to attach it once the push is out.
    // Counts are filled in below; a row stuck at zero means the send itself
    // died, which is worth seeing.
    const historyId = await insertPushHistory({
      adminUsername,
      title,
      body: pushBody,
      targetFilter,
      totalSent: tokenRows.length,
      successCount: 0,
      failCount: 0,
      invalidTokens: 0,
    });

    const result = await sendBroadcastPush(tokenRows, title, pushBody,
      { type: 'broadcast', pushId: historyId });

    // Anything FCM rejected as unregistered is a device that is gone. Marked,
    // not erased — see markFcmTokensInvalid.
    await markFcmTokensInvalid(result.invalidUserIds || []);

    // Build nickname map from tokenRows
    const nicknameMap = {};
    for (const row of tokenRows) {
      nicknameMap[row.id] = row.nickname;
    }

    await updatePushHistoryCounts(historyId, {
      successCount: result.successCount,
      failCount: result.failCount,
      invalidTokens: (result.invalidUserIds || []).length,
    });

    // Build and save recipients
    const recipients = (result.results || []).map(r => ({
      userId: r.userId,
      nickname: nicknameMap[r.userId] || 'unknown',
      status: r.invalid ? 'invalid_token' : (r.success ? 'success' : 'fail'),
    }));
    if (recipients.length > 0) {
      await insertPushRecipients(historyId, recipients);
    }

    let msg;
    if (result.error) {
      msg = `실패: ${result.error} (이력 #${historyId}에 기록됨) — 전체 ${tokenRows.length}명`;
    } else {
      msg = `발송 완료 — 전체 ${tokenRows.length}명, 성공 ${result.successCount}, 실패 ${result.failCount}, 무효토큰 ${result.invalidUserIds.length}`;
    }
    return redirect(res, '/tc-backstage/push?result=' + encodeURIComponent(msg));
  }

  // Push detail page
  const pushDetailMatch = pathname.match(/^\/tc-backstage\/push\/(\d+)$/);
  if (pushDetailMatch && method === 'GET') {
    const pushId = parseInt(pushDetailMatch[1]);
    const page = parseInt(url.searchParams.get('page')) || 1;
    const data = await getPushHistoryDetail(pushId, page, 50);
    if (!data) return html(res, layout('찾을 수 없음', '<div class="empty">발송 이력을 찾을 수 없습니다</div>', 'push'), 404);

    const h = data.history;
    const filterLabel = h.target_filter === 'ios' ? 'iOS' : h.target_filter === 'android' ? 'Android' : '전체';
    const filterBadge = h.target_filter === 'ios' ? '<span class="badge" style="background:#e3f2fd;color:#1565c0">iOS</span>'
      : h.target_filter === 'android' ? '<span class="badge" style="background:#e8f5e9;color:#2e7d32">Android</span>'
      : '<span class="badge" style="background:#f5f5f5;color:#333">전체</span>';

    const statusBadgePush = (status) => {
      if (status === 'success') return '<span class="badge" style="background:#e8f5e9;color:#2e7d32">성공</span>';
      if (status === 'invalid_token') return '<span class="badge" style="background:#fff3e0;color:#e65100">무효토큰</span>';
      return '<span class="badge" style="background:#ffebee;color:#c62828">실패</span>';
    };

    let recipientTable;
    if (data.recipients.length > 0) {
      recipientTable = `<div class="table-wrap"><table>
        <tr><th>닉네임</th><th>상태</th></tr>
        ${data.recipients.map(r => `<tr>
          <td><a href="/tc-backstage/users/${encodeURIComponent(r.nickname)}">${escapeHtml(r.nickname)}</a></td>
          <td>${statusBadgePush(r.status)}</td>
        </tr>`).join('')}
      </table></div>
      ${pagination(data.page, data.total, data.limit, `/tc-backstage/push/${pushId}`)}`;
    } else {
      recipientTable = '<div class="empty">수신자 기록 없음</div>';
    }

    const content = `
      <h1 class="page-title">발송 상세 #${h.id}</h1>
      <div class="card">
        <div class="detail-grid">
          <div class="label">관리자</div><div class="value">${escapeHtml(h.admin_username)}</div>
          <div class="label">제목</div><div class="value">${escapeHtml(h.title)}</div>
          <div class="label">내용</div><div class="value" style="white-space:pre-wrap">${escapeHtml(h.body)}</div>
          <div class="label">대상</div><div class="value">${filterBadge}</div>
          <div class="label">전체 발송</div><div class="value">${h.total_sent}명</div>
          <div class="label">성공</div><div class="value" style="color:#2e7d32;font-weight:600">${h.success_count}</div>
          <div class="label">실패</div><div class="value" style="color:#c62828;font-weight:600">${h.fail_count}</div>
          <div class="label">무효토큰</div><div class="value" style="color:#e65100;font-weight:600">${h.invalid_tokens}</div>
          <div class="label">발송일시</div><div class="value">${formatDate(h.created_at)}</div>
        </div>
      </div>
      <div class="card" style="margin-top:16px">
        <h3>수신자 목록 (${formatNumber(data.total)}명)</h3>
        ${recipientTable}
      </div>
      <a href="/tc-backstage/push" class="btn btn-secondary" style="margin-top:12px">목록으로</a>
    `;
    return html(res, layout(`발송 상세 #${h.id}`, content, 'push'));
  }

  // 404
  html(res, layout('찾을 수 없음', '<div class="empty">페이지를 찾을 수 없습니다</div>'), 404);
}

module.exports = { handleAdminRoute, SHOP_EFFECT_TYPES, SHOP_CATEGORIES };
