import Venue.Engine

/-! Creation effects in the unified engine. The runtime supplies the rent
schedule. Transaction fees are external. The local comparison uses a
separate fee payer and a new system address at zero lamports. -/
namespace Venue.Rent
open Wire CashAccounts CashWire Governance

structure Schedule where
  base : Nat
  rate : Nat

def minimum (r : Schedule) (size : Nat) := r.base + r.rate*size

structure Invocation where
  program : Key
  accounts : List Key
  data : Bytes
  deriving DecidableEq

structure Plan where
  debit : Nat
  balances : List Nat
  calls : List Invocation

def create (payer : Key) (a : Raw) (n : Nat) : Invocation :=
  ⟨0,[payer,a.account.key],encode 4 0 ++ encode 8 n ++ encode 8 a.data.length ++ asBytes a.account.program⟩

def initToken (tok : Key) (a : Raw) : Invocation :=
  ⟨tok,[a.account.key,key a 0],[18] ++ field a 32 32⟩

def charge (r : Schedule) (rt : Runtime) (payer : Key) (old post : Raw) (cash : Nat) :
    Option (Nat × List Invocation) := do
  guard (old.account.key == post.account.key && cash < 2^64)
  if old.account.program == post.account.program then return (0,[])
  let n := minimum r post.data.length
  let token := post.account.program == rt.token
  guard (cash == 0 && old.account.program == 0 && !old.executable && old.data.isEmpty &&
    old.account.writable && old.account.key != payer && 0 < n && n < 2^64 &&
    post.data.length < 2^64 && (post.account.program == rt.clearing || (token && post.data.length == 165)))
  return (n, [create payer post n] ++ if token then [initToken rt.token post] else [])

def collect (r : Schedule) (rt : Runtime) (payer : Key) :
    List Raw → List Raw → List Nat → Option Plan
  | [],[],[] => some ⟨0,[],[]⟩
  | a::as,b::bs,x::xs => do
    let (cost,ix) ← charge r rt payer a b x
    let tail ← collect r rt payer as bs xs
    return ⟨cost+tail.debit,(x+cost)::tail.balances,ix ++ tail.calls⟩
  | _,_,_ => none

def settle (r : Schedule) (rt : Runtime) (pre post : List Raw) (funds : List Nat) :
    Option (List Nat × List Invocation) := do
  let payer::xs := pre | none
  let first::ys := post | none
  let initial::rest := funds | none
  guard (first.account.key == payer.account.key && first.account.program == payer.account.program &&
    initial < 2^64)
  let plan ← collect r rt payer.account.key xs ys rest
  guard (plan.debit ≤ initial && (plan.debit == 0 || (payer.signer && payer.account.writable &&
    payer.account.program == 0 && !payer.executable && payer.data.isEmpty)))
  return ((initial-plan.debit)::plan.balances,plan.calls)

theorem chargeBound {r : Schedule} {rt : Runtime} {payer : Key} {a b : Raw} {x cost : Nat}
    {calls : List Invocation} (h : charge r rt payer a b x = some (cost,calls)) :
    a.account.key = b.account.key ∧ x + cost < 2^64 ∧
      ((a.account.program = b.account.program ∧ cost = 0 ∧ calls = []) ∨
       (a.account.program = 0 ∧ a.account.writable ∧ a.account.key ≠ payer ∧ x = 0 ∧
        0 < cost ∧ cost = minimum r b.data.length ∧
        calls = [create payer b cost] ++ if b.account.program == rt.token then [initToken rt.token b] else [])) := by
  simp [charge,Option.bind_eq_some_iff,OwnerContract.guarded] at h
  obtain ⟨⟨hk,_⟩,h⟩ := h
  split at h
  · simp at h
    grind
  · simp [Option.bind_eq_some_iff,OwnerContract.guarded] at h
    grind

theorem collected {r : Schedule} {rt : Runtime} {payer : Key} {pre post : List Raw} {funds : List Nat}
    {plan : Plan} (h : collect r rt payer pre post funds = some plan) :
    plan.balances.sum = funds.sum + plan.debit ∧
    plan.balances.length = pre.length ∧ pre.length = post.length ∧ post.length = funds.length ∧
    (∀ x ∈ plan.balances, x < 2^64) := by
  induction pre generalizing post funds plan with
  | nil =>
    cases post <;> cases funds <;> simp [collect] at h
    subst plan; simp
  | cons a as ih =>
    cases post <;> cases funds <;> simp [collect,Option.bind_eq_some_iff,Prod.exists] at h
    obtain ⟨n,ix,ok,t,ht,rfl⟩ := h
    obtain ⟨sum,len,pairs,flen,bound⟩ := ih ht
    have lim := (chargeBound ok).2.1
    simp only [List.sum_cons,List.length_cons,List.mem_cons]
    refine ⟨by omega,by omega,by omega,by omega,?_⟩
    intro x hx
    rcases hx with rfl|hx
    · exact lim
    · exact bound x hx

theorem conserved {r : Schedule} {rt : Runtime} {pre post : List Raw} {funds out : List Nat}
    {ix : List Invocation} (h : settle r rt pre post funds = some (out,ix)) :
    out.sum = funds.sum ∧ out.length = funds.length ∧ out.length = pre.length ∧
    pre.length = post.length ∧ ∀ x ∈ out, x < 2^64 := by
  cases pre <;> cases post <;> cases funds <;>
    simp [settle,Option.bind_eq_some_iff,OwnerContract.guarded] at h
  obtain ⟨⟨_,_⟩,p,ok,⟨le,_⟩,rfl,_⟩ := h
  obtain ⟨sum,len,pairs,flen,bound⟩ := collected ok
  simp only [List.sum_cons,List.length_cons,List.mem_cons]
  refine ⟨by omega,by omega,by omega,by omega,?_⟩
  intro x hx
  rcases hx with rfl|hx
  · omega
  · exact bound x hx

/- For fresh accounts after the runtime has checked the account context,
Anchor issues creation calls before the handler's business rules run. Derive
their order and sizes without reading the handler result. -/
structure Step where
  cost : Nat
  call : Invocation

def allocations : String → List (Nat × Nat)
  | "initialize_protocol" => [(1,42)]
  | "initialize_domain" => [(3,82),(5,165),(6,76)]
  | "list_market" => [(3,83),(4,51)]
  | "initialize_signing_domain" => [(3,76)]
  | "grant_role" => [(4,88)]
  | "create_margin" => [(2,1698)]
  | "create_isolated_position" => [(3,157)]
  | "configure_risk_layout" => [(3,64)]
  | "prepare_directory_root" | "prepare_directory_child" => [(2,34)]
  | "prepare_tick_page" => [(2,4393)]
  | "prepare_trader_residual" => [(3,100)]
  | "prepare_cross_record" => [(2,124)]
  | "prepare_position_record" => [(4,124)]
  | "initialize_local_risk" => [(5,243)]
  | "initialize_funding" => [(6,283),(7,150)]
  | _ => []

def steps (r : Schedule) (rt : Runtime) (op : Engine.Entry) (xs : List Raw)
    (funds : List Nat) : Option (List Step) := do
  let payer ← xs.head?
  let items ← (allocations op.name).mapM fun (index,size) => do
    let dest ← xs[index]?
    let cost := minimum r size
    guard (payer.signer && payer.account.writable && payer.account.program == 0 &&
      !payer.executable && payer.data.isEmpty && funds[index]? == some 0 &&
      dest.account.key != payer.account.key && dest.account.program == 0 &&
      dest.account.writable && !dest.executable && dest.data.isEmpty && 0 < cost && cost < 2^64)
    let token := op.name == "initialize_domain" && index == 5
    let owner := if token then rt.token else rt.clearing
    let sys : Step := ⟨cost,⟨0,[payer.account.key,dest.account.key],
      encode 4 0 ++ encode 8 cost ++ encode 8 size ++ asBytes owner⟩⟩
    if !token then return [sys]
    let mint ← xs[2]?
    let authority ← xs[4]?
    return [sys,⟨0,⟨rt.token,[dest.account.key,mint.account.key],[18] ++ asBytes authority.account.key⟩⟩]
  return items.flatten

def attempt : Nat → List Step → Bool × List Invocation
  | _,[] => (true,[])
  | funds,s::ss =>
    if funds < s.cost then (false,[s.call])
    else
      let tail := attempt (funds-s.cost) ss
      (tail.1,s.call::tail.2)

theorem enough (funds : Nat) (ss : List Step) :
    (attempt funds ss).1 = true ↔ (ss.map Step.cost).sum ≤ funds := by
  induction ss generalizing funds with
  | nil => simp [attempt]
  | cons s ss ih =>
    simp only [attempt,List.map_cons,List.sum_cons]
    split
    · simp only [Bool.false_eq_true, false_iff]; omega
    · rw [ih]; omega

theorem allCalls {funds : Nat} {ss : List Step} (h : (attempt funds ss).1 = true) :
    (attempt funds ss).2 = ss.map Step.call := by
  induction ss generalizing funds with
  | nil => rfl
  | cons s ss ih =>
    simp only [attempt] at h ⊢
    split at h
    · contradiction
    · rename_i le
      simp only [ite_eq_right le,List.map_cons,ih h]

theorem firstFailure (funds : Nat) (ss : List Step) (h : (attempt funds ss).1 = false) :
    ∃ done s rest, ss = done ++ s::rest ∧
      (attempt funds ss).2 = done.map Step.call ++ [s.call] ∧
      (done.map Step.cost).sum ≤ funds ∧ funds < (done.map Step.cost).sum + s.cost := by
  induction ss generalizing funds with
  | nil => contradiction
  | cons s ss ih =>
    simp only [attempt] at h ⊢
    split at h
    · rename_i lt
      exact ⟨[],s,ss,rfl,by simp [lt],by simp,by simpa using lt⟩
    · rename_i le
      obtain ⟨done,f,rest,he,calls,bound,fail⟩ := ih _ h
      refine ⟨s::done,f,rest,by rw [he,List.cons_append],?_,?_,?_⟩
      · simp only [ite_eq_right le,calls,List.map_cons,List.cons_append]
      · simp only [List.map_cons,List.sum_cons]; omega
      · simp only [List.map_cons,List.sum_cons]; omega

structure Result where
  report : Engine.Report
  balances : List Nat
  committed : List Invocation
  attempted : List Invocation

-- This payer starts rent exempt and owns an empty System account.
def leavesDust (r : Schedule) (cash : Nat) (ss : List Step) : Bool :=
  let cost := (ss.map Step.cost).sum
  decide (0 < cost ∧ cost < cash ∧ cash < cost + r.base)

def finalize (r : Schedule) (rt : Runtime) (xs : List Raw) (funds : List Nat)
    (ss : List Step) (report : Engine.Report) : Option Result := do
  let cash ← funds.head?
  let (paid,calls) := attempt cash ss
  if !paid || !report.accepted || leavesDust r cash ss then return ⟨Engine.stop xs,funds,[],calls⟩
  let (out,effects) ← settle r rt xs report.post funds
  guard (effects = calls ∧ out.head? = some (cash - (ss.map Step.cost).sum))
  return ⟨report,out,effects,calls⟩

theorem rollback (r : Schedule) (rt : Runtime) (xs : List Raw) (cash : Nat) (tail : List Nat)
    (ss : List Step) (report : Engine.Report)
    (h : cash < (ss.map Step.cost).sum ∨ report.accepted = false ∨ leavesDust r cash ss = true) :
    finalize r rt xs (cash::tail) ss report =
      some ⟨Engine.stop xs,cash::tail,[],(attempt cash ss).2⟩ := by
  rcases h with short|rejected|dust
  · have fail : (attempt cash ss).1 ≠ true := mt (enough cash ss).mp (Nat.not_le_of_lt short)
    simp [finalize,fail]
  · simp [finalize,rejected]
  · simp [finalize,dust]

theorem accepted {r : Schedule} {rt : Runtime} {xs : List Raw} {cash : Nat} {tail : List Nat}
    {ss : List Step} {report : Engine.Report} {result : Result}
    (hf : finalize r rt xs (cash::tail) ss report = some result)
    (ha : result.report.accepted = true) :
    result.report = report ∧ (ss.map Step.cost).sum ≤ cash ∧
    (result.balances.head? = some (cash - (ss.map Step.cost).sum)) ∧
    ((ss.map Step.cost).sum = 0 ∨ cash = (ss.map Step.cost).sum ∨
      (ss.map Step.cost).sum + r.base ≤ cash) ∧
    result.attempted = ss.map Step.call ∧ result.committed = result.attempted ∧
    result.balances.sum = (cash::tail).sum ∧ ∀ x ∈ result.balances, x < 2^64 := by
  simp [finalize] at hf
  split at hf
  · cases hf; contradiction
  · rename_i pass
    simp [Option.bind_eq_some_iff,Prod.exists,OwnerContract.guarded] at hf
    obtain ⟨out,calls,settled,⟨eq,head⟩,rfl⟩ := hf
    simp at pass
    have paid := pass.1.1
    have affordable := (enough cash ss).mp paid
    have clean := pass.2
    simp [leavesDust] at clean
    have safe := conserved settled
    exact ⟨rfl,affordable,head,by omega,allCalls paid,eq,safe.1,safe.2.2.2.2⟩

end Venue.Rent
