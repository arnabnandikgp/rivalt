import BankRiskBank

namespace Program.BankRiskDecision
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankTable BankAuthority BankObserved Governance GovernInput GovernCheck
variable {xs : List SerializedAccSpec} {e : Env} {i j n used : Nat} {code : Ptr}
open BankWire BankSetupWire BankSetupTable ObserveRiskRoute BankSetupRisk
open CreateBank BankRiskBank
variable {keys : Nat → Key} {oracle : Key} {lookup : Derive}

/- The caller's signed request and the actual serialized descriptor balances.
The receiver and address oracle are parameters of the external environment. -/
def Eligible (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : Env) :=
  ObserveAccess.Authorized e (row s p xs 0) (row s p xs 1) (row s p xs 2)
    (row s p xs 3) (row s p xs 4) ∧
  CreateFresh.Ready (row s p xs 0) (row s p xs 5) (row s p xs 6) (descriptor xs 5).lamports ∧
  ObserveRisk.eligible e (row s p xs 3) (row s p xs 4) (cap s p xs len) ∧
  (∃ b, e.derive (ObserveRisk.seeds (row s p xs 2) (row s p xs 3)) =
    some ((row s p xs 5).account.key,b)) ∧
  cost s 243 ≤ (descriptor xs 0).lamports.toNat

def Request (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : Env) (keys : Nat → Key) :=
  (message s p xs len).take 8 = riskTag ∧ 10 ≤ len ∧ xs.length = 7 ∧
  BankAlias.Distinct keys xs.length ∧ Eligible s p xs len e

abbrev Agreement (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : Env)
    (oracle : Key) (lookup : Derive) :=
  ObserveRiskEntry.Allowed s (slots p xs len) e oracle lookup (row s p xs 0) (row s p xs 1)
    (row s p xs 2) (row s p xs 3) (row s p xs 4) (row s p xs 5) (row s p xs 6) (cap s p xs len)

variable (h : BankRiskBank.Runtime s p xs len e keys)
include h

theorem layout (r : Request s p xs len e keys) : Layout xs (receiver s p xs len) len := by
  obtain ⟨_,wide,count,dist,⟨root,mk,st⟩,ready,_⟩ := r
  have orig := (BankAlias.distinct h.canonical).mpr dist
  simp only [Governance.market,Governance.state,Bool.and_eq_true,
    GovernContract.record_iff] at mk st
  exact ⟨count,wide,⟨BankContractBody.parents h.id orig (by omega) root,
    BankContractBody.field h.id orig (by omega) mk.1,BankContractBody.field h.id orig (by omega) st.1⟩,
    orig _ (by omega),orig _ (by omega),ready.2.2.2.1⟩

theorem allowed (shape : Layout xs (receiver s p xs len) len) (oracle : Key) (lookup : Derive) :
    Agreement s p xs len e oracle lookup ↔ Eligible s p xs len e := by
  have tab := (context h shape).table
  have cnt := shape.count
  have cash : funds s (slots p xs len).g = (descriptor xs 0).lamports.toNat :=
    congrArg UInt64.toNat (slot tab (i := 0) (by omega)).balance
  unfold Agreement ObserveRiskEntry.Allowed Eligible
  rw [cash,shape.empty]
  constructor
  · rintro ⟨paid,_,ok⟩
    obtain ⟨root,ready,good,b,addr,_⟩ := (ObserveRisk.host ..).mp ok
    exact ⟨root,ready,good,⟨b,addr⟩,paid⟩
  · rintro ⟨root,ready,good,⟨b,addr⟩,paid⟩
    exact ⟨paid,_,(ObserveRisk.host ..).mpr ⟨root,ready,good,b,addr,rfl⟩⟩

variable (tag : (message s p xs len).take 8 = riskTag)
include tag

theorem decision : (∃ t, ObserveSetup.entry p s = .ok () t) ↔ Request s p xs len e keys := by
  constructor
  · rintro ⟨t,ok⟩
    have body := (required h.serialized tag (by have := h.room;omega) ok).1
    have link := BankRiskBank.link h body tag
    exact ⟨tag,body.wide,body.count,(BankAlias.distinct h.canonical).mp (BankSetupRisk.unique body),
      (allowed h body 0 e.derive).mp ((ObserveRiskEntry.accepted link 0 e.derive).mp ⟨t,ok⟩)⟩
  · intro req
    have body := layout h req
    exact (ObserveRiskEntry.accepted (BankRiskBank.link h body tag) 0 e.derive).mpr
      ((allowed h body 0 e.derive).mpr req.2.2.2.2)

theorem refused : (¬ Request s p xs len e keys) ↔
    ∃ c v, ObserveSetup.entry p s = .err c v ∧ OwnerReceipt.visible s (ObserveSetup.entry p s) = s := by
  rw [← decision h tag]
  refine ⟨BankShape.rollback,?_⟩
  rintro ⟨_,_,err,_⟩ ⟨_,ok⟩
  rw [err] at ok
  contradiction

end Program.BankRiskDecision
