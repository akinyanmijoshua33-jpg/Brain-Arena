// Configure the public Supabase publishable key here. Never put a service-role key in this file.
const SUPABASE_URL="https://wgticiijleeurkhoztlf.supabase.co";
const SUPABASE_ANON_KEY="sb_publishable_upur5uILYLF32ymOFf18Xg_mAQ1Byhc";
const ADMIN_EMAIL="akinyanmijoshua531@gmail.com", ACCOUNT_NUMBER="9021669942";
const sb=window.supabase&&SUPABASE_ANON_KEY.startsWith("sb_publishable_")?window.supabase.createClient(SUPABASE_URL,SUPABASE_ANON_KEY):null;
const $=id=>document.getElementById(id), screens=["home","subjects","payment","quiz","results","admin","how"];
function show(name){screens.forEach(s=>$(s).classList.toggle("hidden",s!==name));scrollTo({top:0,behavior:"smooth"})}
let catalog=[], subject="", qs=[], qi=0, score=0, chosen=null, answers=[], activeSetMeta=null;
function active(){let a=JSON.parse(localStorage.getItem("ba_access")||"null");return a&&Date.now()<new Date(a.expires_at).getTime()}

function fillSelect(el,items,placeholder,selected){
  el.innerHTML="";
  const first=document.createElement("option");
  first.value="";
  first.textContent=placeholder;
  el.appendChild(first);
  items.forEach(item=>{
    const option=document.createElement("option");
    option.value=String(item.value);
    option.textContent=item.label;
    el.appendChild(option);
  });
  if(selected && items.some(item=>String(item.value)===String(selected))) el.value=String(selected);
  else if(items.length) el.value=String(items[0].value);
}
function refreshPicker(){
  const board=$("examBoard").value;
  const boardSets=catalog.filter(item=>item.exam_board===board);
  const yearSelect=$("examYear");
  const previousYear=yearSelect.value;

  if(board==="School Practice"){
    $("examYearWrap").classList.add("hidden");
    yearSelect.innerHTML='<option value="">Not applicable</option>';
  }else{
    $("examYearWrap").classList.remove("hidden");
    const years=[...new Set(boardSets.map(item=>item.exam_year).filter(year=>year!==null))].sort((a,b)=>b-a);
    fillSelect(yearSelect,years.map(year=>({value:year,label:String(year)})),"No verified years available",previousYear);
  }

  const selectedYear=board==="School Practice"?null:(yearSelect.value?Number(yearSelect.value):null);
  const yearSets=boardSets.filter(item=>item.exam_year===selectedYear);
  const previousSubject=$("examSubject").value;
  const subjectNames=[...new Set(yearSets.map(item=>item.subject_name))].sort((a,b)=>a.localeCompare(b));
  fillSelect($("examSubject"),subjectNames.map(name=>({value:name,label:name})),"No subjects available",previousSubject);

  const selectedSubject=$("examSubject").value;
  const subjectSets=yearSets.filter(item=>item.subject_name===selectedSubject);
  const previousDifficulty=$("examDifficulty").value;
  const availableDifficulties=["Foundation","Intermediate","Advanced"].filter(level=>subjectSets.some(item=>item.difficulty===level));
  fillSelect($("examDifficulty"),availableDifficulties.map(level=>({value:level,label:level})),"No difficulty sets available",previousDifficulty);

  const selectedDifficulty=$("examDifficulty").value;
  const selectedSet=subjectSets.find(item=>item.difficulty===selectedDifficulty);
  const message=$("pastQuestionMessage");
  message.className="muted";

  if(board!=="School Practice" && !boardSets.some(item=>item.exam_year!==null)){
    message.textContent="No source-verified "+board+" exam years are available yet. Official questions will appear here after their sources are checked.";
  }else if(!selectedSet){
    message.textContent="No question set is available for this selection yet.";
  }else if(board==="School Practice"){
    message.textContent=selectedSet.question_count+" original practice questions are available at "+selectedDifficulty+" difficulty.";
  }else{
    message.textContent=selectedSet.question_count+" source-verified "+board+" questions are available for "+selectedYear+" at "+selectedDifficulty+" difficulty.";
  }
}
async function loadCatalog(){
  const message=$("pastQuestionMessage");
  message.className="muted";
  message.textContent="Loading available question sets…";
  if(!sb){
    message.className="error";
    message.textContent="Supabase is not connected. The question catalogue cannot be loaded.";
    return;
  }
  const {data,error}=await sb.rpc("get_past_question_catalog");
  if(error){
    message.className="error";
    message.textContent="Could not load question sets: "+error.message;
    return;
  }
  catalog=data||[];
  refreshPicker();
  if(!catalog.length) message.textContent="No published question sets are available yet.";
}
function shuffleQuestions(items){
  for(let i=items.length-1;i>0;i--){
    const j=Math.floor(Math.random()*(i+1));
    [items[i],items[j]]=[items[j],items[i]];
  }
  return items;
}
async function startSelectedSet(){
  if(!active()){
    show("subjects");
    $("lockedPanel").classList.remove("hidden");
    $("accessStatus").textContent="Premium is locked. Submit payment for admin approval to unlock practice.";
    return;
  }
  if(!sb){
    $("pastQuestionMessage").className="error";
    $("pastQuestionMessage").textContent="Supabase is not connected.";
    return;
  }

  const board=$("examBoard").value;
  const year=board==="School Practice"?null:($("examYear").value?Number($("examYear").value):null);
  const selectedSubject=$("examSubject").value;
  const difficulty=$("examDifficulty").value;
  const message=$("pastQuestionMessage");
  const button=$("startPastQuestions");

  if(!selectedSubject || !difficulty || (board!=="School Practice" && year===null)){
    message.className="error";
    message.textContent="Choose an available exam year, subject and difficulty.";
    return;
  }

  button.disabled=true;
  button.textContent="Loading questions…";
  message.className="muted";
  message.textContent="Preparing your question set…";

  try{
    const {data,error}=await sb.rpc("get_past_question_set",{
      p_exam_board:board,
      p_exam_year:year,
      p_subject_name:selectedSubject,
      p_difficulty:difficulty
    });
    if(error) throw error;
    if(!Array.isArray(data) || data.length===0) throw new Error("No questions were returned for this selection.");
    if(board==="School Practice" && data.length!==80) throw new Error("This practice set is incomplete. It must contain exactly 80 questions.");

    subject=selectedSubject;
    activeSetMeta={exam_board:board,exam_year:year,difficulty,question_type:data[0].question_type,source_verified:data.every(item=>item.source_verified===true)};
    qs=data.map(item=>({
      id:item.id,
      q:item.question_text,
      opts:[item.option_a,item.option_b,item.option_c,item.option_d],
      ans:item.correct_option,
      why:item.explanation||"",
      source_name:item.source_name||"",
      source_url:item.source_url||""
    }));
    if(board==="School Practice") shuffleQuestions(qs);

    qi=0;
    score=0;
    chosen=null;
    answers=[];
    $("quizTitle").textContent=subject+" · "+board+(year?" "+year:"")+" · "+difficulty;
    message.className="success";
    message.textContent=qs.length+" questions loaded successfully.";
    show("quiz");
    drawQ();
  }catch(err){
    message.className="error";
    message.textContent=err.message||"Could not load this question set.";
  }finally{
    button.disabled=false;
    button.textContent="Start question set →";
  }
}
function drawQ(){
  chosen=null;
  const q=qs[qi];
  $("questionCount").textContent="Question "+(qi+1)+" of "+qs.length;
  $("scoreNow").textContent="Score: "+score;
  $("progressFill").style.width=(qi/qs.length*100)+"%";
  const source=q.source_name?" · Source: "+q.source_name:"";
  $("questionTopic").textContent=activeSetMeta.exam_board+(activeSetMeta.exam_year?" "+activeSetMeta.exam_year:"")+" · "+activeSetMeta.difficulty+source;
  $("questionText").textContent=q.q;
  $("options").innerHTML="";
  $("explanation").classList.add("hidden");
  $("explanation").replaceChildren();
  $("nextQuestion").disabled=true;
  $("nextQuestion").textContent=qi===qs.length-1?"Finish set ✓":"Next question →";
  q.opts.forEach((option,index)=>{
    const button=document.createElement("button");
    button.className="option";
    button.textContent=String.fromCharCode(65+index)+". "+option;
    button.onclick=()=>answer(index,button);
    $("options").appendChild(button);
  });
}


function answer(i,b){
  if(chosen!==null) return;
  chosen=i;
  const q=qs[qi];
  const selected=String.fromCharCode(65+i);
  const correct=selected===q.ans;
  [...$("options").children].forEach((element,index)=>{
    element.disabled=true;
    if(String.fromCharCode(65+index)===q.ans) element.classList.add("correct");
  });
  if(!correct) b.classList.add("wrong");
  else score++;
  answers.push({question:q.q,selected,correct:q.ans,was_correct:correct,explanation:q.why,options:q.opts});
  $("scoreNow").textContent="Score: "+score;

  const explanation=$("explanation");
  explanation.replaceChildren();
  const heading=document.createElement("b");
  heading.textContent=correct?"Correct!":"Not quite — learn from it.";
  const paragraph=document.createElement("p");
  paragraph.textContent=q.why;
  explanation.append(heading,paragraph);
  explanation.classList.remove("hidden");
  $("nextQuestion").disabled=false;
}

function renderAnswerReview(){
  const review=$("answerReview");
  review.replaceChildren();
  answers.forEach((item,index)=>{
    const card=document.createElement("article");
    card.className="answer-review-item";

    const title=document.createElement("h4");
    title.textContent="Question "+(index+1)+": "+item.question;

    const status=document.createElement("p");
    status.className=item.was_correct?"review-correct":"review-wrong";
    status.textContent=item.was_correct?"Your answer was correct.":"Your answer was not correct.";

    const selectedIndex=item.selected.charCodeAt(0)-65;
    const correctIndex=item.correct.charCodeAt(0)-65;
    const selected=document.createElement("p");
    selected.textContent="Your answer: "+item.selected+". "+(item.options[selectedIndex]||"");
    const correct=document.createElement("p");
    correct.textContent="Correct answer: "+item.correct+". "+(item.options[correctIndex]||"");
    const explanation=document.createElement("p");
    explanation.textContent="Explanation: "+(item.explanation||"No explanation has been added yet.");

    const ask=document.createElement("button");
    ask.className="secondary";
    ask.textContent="Ask AI about this answer";
    const feedback=document.createElement("p");
    feedback.className="muted";

    ask.onclick=async()=>{
      const optionLines=item.options.map((option,i)=>String.fromCharCode(65+i)+". "+option).join("\n");
      const prompt="Please explain this question in simple, step-by-step language.\n\nQuestion: "+item.question+"\n\nOptions:\n"+optionLines+"\n\nMy answer: "+item.selected+"\nCorrect answer: "+item.correct+"\n\nCurrent explanation: "+(item.explanation||"Not provided");
      window.open("https://chatgpt.com","_blank","noopener");
      try{
        await navigator.clipboard.writeText(prompt);
        feedback.textContent="Question copied. Paste it into ChatGPT in the new tab.";
      }catch(error){
        const fallback=document.createElement("textarea");
        fallback.value=prompt;
        fallback.setAttribute("aria-label","Prompt to copy into ChatGPT");
        card.appendChild(fallback);
        fallback.focus();
        fallback.select();
        feedback.textContent="Automatic copy was blocked. Copy the prompt from the text box.";
      }
    };

    card.append(title,status,selected,correct,explanation,ask,feedback);
    review.appendChild(card);
  });
  review.classList.add("hidden");
  $("viewAllAnswers").textContent="View all answers";
}

async function finish(){
  const total=qs.length;
  const history=JSON.parse(localStorage.getItem("ba_results")||"[]");
  history.push({
    exam_board:activeSetMeta.exam_board,
    exam_year:activeSetMeta.exam_year,
    subject,
    difficulty:activeSetMeta.difficulty,
    score,
    total,
    completed_at:new Date().toISOString(),
    answers
  });
  localStorage.setItem("ba_results",JSON.stringify(history));

  const email=localStorage.getItem("ba_student_email");
  if(sb&&email){
    const {error}=await sb.from("quiz_results").insert({
      student_email:email,
      subject:subject+" ("+activeSetMeta.exam_board+" "+(activeSetMeta.exam_year||"Practice")+" "+activeSetMeta.difficulty+")",
      score,
      total_questions:total,
      answers
    });
    if(error) console.warn(error.message);
  }

  const percentage=Math.round(score/total*100);
  $("finalScore").textContent=score+"/"+total;
  $("resultTitle").textContent=percentage>=80?"Excellent work!":percentage>=50?"Good effort!":"Keep practising!";
  $("resultSummary").textContent="You scored "+percentage+"% in "+subject+" at "+activeSetMeta.difficulty+" difficulty.";
  $("resultSaved").textContent="Your result and selected answers are saved on this device.";
  renderAnswerReview();
  show("results");
}

$("startBtn").onclick=async()=>{show("subjects");await loadCatalog()};$("howBtn").onclick=()=>show("how");$("homeLink").onclick=e=>{e.preventDefault();show("home")};document.querySelectorAll("[data-home]").forEach(b=>b.onclick=()=>show("home"));document.querySelectorAll("[data-subjects]").forEach(b=>b.onclick=async()=>{show("subjects");await loadCatalog()});$("payNow").onclick=()=>show("payment");$("examBoard").addEventListener("change",refreshPicker);$("examYear").addEventListener("change",refreshPicker);$("examSubject").addEventListener("change",refreshPicker);$("examDifficulty").addEventListener("change",refreshPicker);$("startPastQuestions").onclick=startSelectedSet;$("viewAllAnswers").onclick=()=>{const review=$("answerReview");const hidden=review.classList.toggle("hidden");$("viewAllAnswers").textContent=hidden?"View all answers":"Hide answer review";};$("copyAccount").onclick=async()=>{try{await navigator.clipboard.writeText(ACCOUNT_NUMBER);$("copyAccount").textContent="Copied!"}catch(e){$("copyAccount").textContent=ACCOUNT_NUMBER}};
$("paymentForm").addEventListener("submit",async e=>{e.preventDefault();let msg=$("paymentMessage"),btn=$("submitPayment");msg.className="";msg.textContent="";if(!sb){msg.className="error";msg.textContent="Supabase is not connected. App manager: add the Supabase publishable key in app.js and complete the setup in README.md before taking real payments.";return}let file=$("receipt").files[0];if(!file){msg.className="error";msg.textContent="Please attach the transfer receipt.";return}if(file.size>5*1024*1024){msg.className="error";msg.textContent="Receipt must be 5 MB or smaller.";return}let payload={student_name:$("studentName").value.trim(),student_email:$("studentEmail").value.trim().toLowerCase(),payment_reference:$("paymentRef").value.trim(),payment_date:new Date($("paymentTime").value).toISOString(),note:$("paymentNote").value.trim()};btn.disabled=true;btn.textContent="Submitting…";try{let path=`${Date.now()}-${crypto.randomUUID()}.${(file.name.split(".").pop()||"bin").replace(/[^a-z0-9]/gi,"")}`;let up=await sb.storage.from("payment-receipts").upload(path,file,{contentType:file.type||"application/octet-stream"});if(up.error)throw new Error("Receipt upload failed: "+up.error.message);let res=await sb.from("payment_submissions").insert({...payload,receipt_path:up.data.path,status:"pending"});if(res.error){await sb.storage.from("payment-receipts").remove([up.data.path]);throw new Error("Submission failed: "+res.error.message)}localStorage.setItem("ba_student_email",payload.student_email);msg.className="success";msg.textContent="Submission received for admin review. It is NOT approved yet. Wait for the administrator's decision. Admin email notification still needs server-side setup.";e.target.reset()}catch(err){msg.className="error";msg.textContent=err.message||"Submission failed. Please try again.";console.error(err)}finally{btn.disabled=false;btn.textContent="Submit for admin approval"}});
$("nextQuestion").onclick=()=>{if(chosen===null)return;if(qi<qs.length-1){qi++;drawQ()}else finish()};$("exitQuiz").onclick=async()=>{show("subjects");await loadCatalog()};$("againBtn").onclick=startSelectedSet;$("adminOpen").onclick=()=>show("admin");
$("adminLogin").onsubmit=async e=>{e.preventDefault();let m=$("adminMessage");if(!sb){m.className="error";m.textContent="Supabase is not connected.";return}let {data,error}=await sb.auth.signInWithPassword({email:$("adminEmail").value.trim(),password:$("adminPassword").value});if(error){m.className="error";m.textContent="Sign-in failed: "+error.message;return}if(data.user.email.toLowerCase()!==ADMIN_EMAIL){await sb.auth.signOut();m.className="error";m.textContent="This is not the designated administrator account.";return}$("adminLoginBox").classList.add("hidden");$("adminDashboard").classList.remove("hidden");loadSubmissions()};
function esc(s){return String(s??"").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]))}
async function loadSubmissions(){let box=$("submissionsList");box.innerHTML="<p>Loading submissions…</p>";let {data,error}=await sb.from("payment_submissions").select("*").order("created_at",{ascending:false}).limit(100);if(error){box.textContent="Could not load submissions: "+error.message;return}box.innerHTML="";if(!data.length){box.textContent="No payment submissions yet.";return}data.forEach(s=>{let el=document.createElement("article");el.className="submission";el.innerHTML=`<b>${esc(s.student_name)}</b> · ${esc(s.student_email)}<p>Reference: ${esc(s.payment_reference)}<br>Paid: ${esc(s.payment_date)}<br>Status: <b>${esc(s.status)}</b><br>Note: ${esc(s.note||"—")}</p><button class="secondary" data-receipt="${esc(s.receipt_path)}">View receipt</button>${s.status==="pending"?`<button class="approve" data-review="approved" data-id="${s.id}">Approve 14 days</button><button class="reject" data-review="rejected" data-id="${s.id}">Reject</button>`:""}<p class="feedback"></p>`;box.appendChild(el)});box.querySelectorAll("[data-receipt]").forEach(b=>b.onclick=async()=>{let {data,error}=await sb.storage.from("payment-receipts").createSignedUrl(b.dataset.receipt,300);if(error)alert(error.message);else open(data.signedUrl,"_blank")});box.querySelectorAll("[data-review]").forEach(b=>b.onclick=async()=>{b.disabled=true;let {error}=await sb.functions.invoke("admin_review",{body:{submission_id:b.dataset.id,decision:b.dataset.review==="approved"?"approve":"reject"}});if(error){b.parentElement.querySelector(".feedback").textContent="Review failed: "+error.message;b.disabled=false}else loadSubmissions()})}
$("refreshAdmin").onclick=loadSubmissions;$("adminLogout").onclick=async()=>{await sb.auth.signOut();$("adminDashboard").classList.add("hidden");$("adminLoginBox").classList.remove("hidden")};$("year").textContent=new Date().getFullYear();
if('serviceWorker' in navigator)window.addEventListener('load',()=>navigator.serviceWorker.register('./sw.js').catch(()=>{}));
