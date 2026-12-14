// Public anon key is designed for browser use. Never put a Supabase service_role key here.
const SUPABASE_URL = 'https://ibywguospuiayygivjzp.supabase.co';
const SUPABASE_ANON_KEY = 'sb_publishable_dSNDlm8zWn6rAb79TspIqw_kG0U8Q7h';
const configured = !SUPABASE_URL.includes('YOUR-PROJECT') && !SUPABASE_ANON_KEY.includes('YOUR_');
const $ = id => document.getElementById(id);
let db=null, selectedCustomer=null, authMode='login';
const show=(id,on=true)=>$(id).classList.toggle('hidden',!on);
// Supabase Email/Password auth is used behind the scenes; customers still enter their mobile number.
// This deterministic alias is not a real mailbox and must not be used for email recovery.
function normalizePhone(input){
  let value=String(input||'').trim().replace(/[\s()-]/g,'');
  if(/^\d{10}$/.test(value)) value='+91'+value;
  else if(/^91\d{10}$/.test(value)) value='+'+value;
  if(!/^\+[1-9]\d{7,14}$/.test(value)) throw new Error('Enter a valid mobile number, e.g. 9876543210 or +919876543210.');
  return value;
}
function phoneLoginEmail(phone){return `customer-${phone.replace(/\D/g,'')}@members.example.com`;}
const msg=(id,text)=>$(id).textContent=text;
if('serviceWorker' in navigator) window.addEventListener('load',()=>navigator.serviceWorker.register('./sw.js').catch(()=>{}));
if(configured && window.supabase){db=window.supabase.createClient(SUPABASE_URL,SUPABASE_ANON_KEY);$('connection').textContent='Connected';show('setupNotice',false);boot();}else{show('setupNotice');$('connection').textContent='Setup needed';}
async function boot(){const {data:{session}}=await db.auth.getSession();if(session) await routeUser(session.user);}
function setAuthMode(mode){
  authMode=mode;
  const registering=mode==='register';
  show('nameWrap',registering);
  show('confirmPasswordWrap',registering);
  $('password').setAttribute('autocomplete',registering?'new-password':'current-password');
  $('password').placeholder=registering?'Create a password (8+ characters)':'Your password';
  $('submitAuth').textContent=registering?'Create account':'Sign in';
  $('toggleAuthMode').textContent=registering?'Already have an account? Sign in':'New here? Create an account';
  $('authIntro').textContent=registering?'Create your loyalty account with your name, mobile number and password. No SMS OTP required.':'Sign in with your mobile number and password. No SMS OTP required.';
  msg('authMessage','');
}
$('toggleAuthMode').onclick=()=>setAuthMode(authMode==='login'?'register':'login');
$('submitAuth').onclick=async()=>{
  if(!db)return;
  let phone;
  const password=$('password').value;
  const name=$('fullName').value.trim();
  try{phone=normalizePhone($('phone').value);}catch(e){msg('authMessage',e.message);return;}
  if(password.length<8){msg('authMessage','Password must be at least 8 characters.');return;}
  if(authMode==='register' && password!==$('confirmPassword').value){msg('authMessage','Passwords do not match.');return;}
  $('submitAuth').disabled=true;
  try{
    if(authMode==='register'){
      if(!name){msg('authMessage','Please enter your name.');return;}
      const email=phoneLoginEmail(phone);
      const {data,error}=await db.auth.signUp({email,password,options:{data:{full_name:name,phone,login_method:'mobile_password'}}});
      if(error){msg('authMessage',error.message);return;}
      if(data.session && data.user){msg('authMessage','Account created successfully. Signing you in…');await routeUser(data.user);}
      else{msg('authMessage','Account created, but automatic sign-in did not complete. Check that Email confirmations are OFF in Supabase, then sign in.');}
    }else{
      const email=phoneLoginEmail(phone);
      const {data,error}=await db.auth.signInWithPassword({email,password});
      if(error){msg('authMessage',error.message);return;}
      await routeUser(data.user);
    }
  } finally {$('submitAuth').disabled=false;}
};
async function routeUser(user){const {data:profile,error}=await db.from('profiles').select('role,full_name').eq('id',user.id).single();if(error){msg('authMessage','Account profile not found. Ask the owner to complete setup.');return;}show('authView',false);if(profile.role==='customer'){show('customerView');$('customerName').textContent=profile.full_name||'Customer';await loadCustomer();}else if(profile.role==='owner'){show('ownerView');await loadOwner();}else if(profile.role==='staff'){show('staffView');}else{msg('authMessage','This account has no permitted role.');show('authView');}}
async function signOut(){await db.auth.signOut();location.reload();}['signOut','staffSignOut','ownerSignOut'].forEach(id=>$(id).onclick=signOut);
async function loadCustomer(){const {data:card}=await db.from('loyalty_cards').select('id,stamp_balance').eq('customer_id',(await db.auth.getUser()).data.user.id).maybeSingle();const balance=card?.stamp_balance||0;$('stampCount').textContent=`${balance} / 10 stamps`;$('stampGrid').innerHTML=Array.from({length:10},(_,i)=>`<div class="stamp ${i<balance?'filled':''}">${i<balance?'✓':i+1}</div>`).join('');const {data:rewards}=await db.from('customer_rewards').select('id,coupon_code,status,expires_at').eq('status','available').order('issued_at',{ascending:false});$('rewardCount').textContent=rewards?.length||0;$('rewardsList').innerHTML=rewards?.length?rewards.map(r=>`<div class="reward-row"><b>₹100 OFF · ${escapeHtml(r.coupon_code)}</b><span>Expires ${new Date(r.expires_at).toLocaleDateString()}</span></div>`).join(''):'No rewards yet. Keep collecting stamps!';const {data:purchases}=await db.from('purchases').select('bill_amount,stamps_awarded,created_at').order('created_at',{ascending:false}).limit(10);$('visitCount').textContent=purchases?.length||0;$('historyList').innerHTML=purchases?.length?purchases.map(p=>`<div class="history-row"><span>${new Date(p.created_at).toLocaleDateString()}</span><b>₹${p.bill_amount} · +${p.stamps_awarded} stamps</b></div>`).join(''):'No purchases recorded yet.';}
$('refreshCustomer').onclick=loadCustomer;
$('lookupCustomer').onclick=async()=>{let phone;try{phone=normalizePhone($('lookupPhone').value);}catch(e){msg('lookupResult',e.message);return;}const {data,error}=await db.rpc('staff_find_customer',{p_phone:phone});if(error||!data?.length){msg('lookupResult',error?.message||'Customer not found.');show('salePanel',false);return;}selectedCustomer=data[0];$('selectedCustomer').textContent=`${selectedCustomer.full_name} · ${selectedCustomer.phone}`;msg('lookupResult','Customer found. Confirm the bill amount below.');show('salePanel');};
$('recordSale').onclick=async()=>{const amount=Number($('billAmount').value);if(!selectedCustomer||!Number.isFinite(amount)||amount<=0){msg('saleMessage','Enter a valid bill amount.');return;}const {data,error}=await db.rpc('staff_record_purchase',{p_customer_id:selectedCustomer.customer_id,p_bill_amount:amount});msg('saleMessage',error?error.message:`Purchase saved. ${data?.stamps_awarded||0} stamp(s) awarded. ${data?.new_balance??0}/10 stamps.`);};
$('redeemCoupon').onclick=async()=>{const {data,error}=await db.rpc('staff_redeem_coupon',{p_coupon_code:$('couponCode').value.trim(),p_bill_amount:Number($('redeemBill').value)});msg('redeemMessage',error?error.message:`Coupon redeemed. Apply ₹${data?.discount_amount||100} discount to this bill.`);};
async function loadOwner(){const [{count:customers},{count:purchases},{data:rows,error}]=await Promise.all([db.from('customers').select('*',{count:'exact',head:true}),db.from('purchases').select('*',{count:'exact',head:true}),db.from('customers').select('customer_id,full_name,phone,created_at').order('created_at',{ascending:false}).limit(50)]);$('totalCustomers').textContent=customers??'—';$('totalPurchases').textContent=purchases??'—';$('customerTable').innerHTML=error?escapeHtml(error.message):rows?.length?rows.map(r=>`<div class="customer-row"><b>${escapeHtml(r.full_name)}</b><span>${escapeHtml(r.phone)}</span></div>`).join(''):'No customers yet.';}
$('refreshOwner').onclick=loadOwner;
function escapeHtml(s){return String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));}
