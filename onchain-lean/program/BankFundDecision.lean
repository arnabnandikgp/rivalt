import BankFundLinked

namespace Program.BankFundDecision
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankTable BankAuthority BankObserved Governance GovernInput GovernCheck
variable {xs : List SerializedAccSpec} {e : Env} {i j n used : Nat} {code : Ptr}
open BankWire BankSetupWire BankSetupTable BankSetupMap ObserveFundBank
variable {v w z : SvmState} {acc : Bool} {b : UInt8} {k q d m g pid : Ptr} {keys : Nat → Key}
open BankFundScope BankFundRequired
variable {num : Ptr} {bs : Bytes} {a : Raw}
open ObserveFundRoute BankSetupSpace

open BankFundService
open BankFundLinked ObserveFundHost
variable {oracle : Key} {lookup : Derive}

/- Only signed inputs, serialized balances and the environment appear in the
request. Both destination balances must be zero before either allocation. -/
def Eligible (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len num : Ptr) (e : Env) :=
  (descriptor xs 6).lamports = 0 ∧ (descriptor xs 7).lamports = 0 ∧
  costBoth s ≤ (descriptor xs 0).lamports.toNat ∧
  ∃ b k, Approved e (row s p xs 0) (row s p xs 1) (row s p xs 2) (row s p xs 3) (row s p xs 4)
    (row s p xs 5) (row s p xs 6) (row s p xs 7) (row s p xs 8) (args s p xs len) num b k

def Request (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : Env) (keys : Nat → Key) :=
  (BankWire.message s p xs len).take 8 = fundTag ∧ xs.length = 9 ∧ BankAlias.Distinct keys xs.length ∧
  ∃ num, ObserveTerms.Form (args s p xs len) num ∧ Eligible s p xs len num e

abbrev Agreement (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : Env)
    (oracle : Key) (lookup : Derive) :=
  ObserveFundEntry.Allowed s (slots p xs len) e oracle lookup (row s p xs 0) (row s p xs 1)
    (row s p xs 2) (row s p xs 3) (row s p xs 4) (row s p xs 5) (row s p xs 6) (row s p xs 7)
    (row s p xs 8) (args s p xs len)

variable (h : BankFundService.Runtime s p xs len e keys)
include h

theorem layout (r : Request s p xs len e keys) : Body xs (receiver s p xs len) := by
  obtain ⟨_,cnt,dist,_,_,one,two,_,_,_,⟨root,mk,st⟩,_,_,_,_,⟨snap,_⟩,_⟩ := r
  have orig := (BankAlias.distinct h.canonical).mpr dist
  simp only [Governance.market,Governance.state,Governance.risk,Bool.and_eq_true,
    GovernContract.record_iff] at mk st snap
  exact ⟨cnt,⟨BankContractBody.parents h.id orig (by omega) root,
    BankContractBody.field h.id orig (by omega) mk.1,BankContractBody.field h.id orig (by omega) st.1⟩,
    BankContractBody.field h.id orig (by omega) snap.1.1.1.1,
    orig _ (by omega),orig _ (by omega),orig _ (by omega),one,two⟩

theorem allowed (body : Body xs (receiver s p xs len)) (form : ObserveTerms.Form (args s p xs len) num)
    (oracle : Key) (lookup : Derive) :
    Agreement s p xs len e oracle lookup ↔ Eligible s p xs len num e := by
  have tab := (context body h).table
  have cnt := body.count
  have cash : CreateBank.funds s (slots p xs len).g = (descriptor xs 0).lamports.toNat :=
    congrArg UInt64.toNat (slot tab (i := 0) (by omega)).balance
  unfold Agreement ObserveFundEntry.Allowed Eligible
  rw [cash]
  constructor
  · rintro ⟨paid,_,_,_,ok⟩
    obtain ⟨b,k,approved,_⟩ := (ObserveFundHost.host form ..).mp ok
    exact ⟨body.first,body.second,paid,b,k,approved⟩
  · rintro ⟨_,_,paid,b,k,approved⟩
    exact ⟨paid,_,_,_,(ObserveFundHost.host form ..).mpr ⟨b,k,approved,rfl,rfl,rfl⟩⟩

variable (sel : (BankWire.message s p xs len).take 8 = fundTag)
include sel

theorem decision : (∃ t, ObserveSetup.entry p s = .ok () t) ↔ Request s p xs len e keys := by
  constructor
  · rintro ⟨t,ok⟩
    obtain ⟨body,num,form⟩ := required h.serialized sel (by have := h.room;omega) h.calls ok
    have link := BankFundLinked.link body h sel form
    exact ⟨sel,body.count,(BankAlias.distinct h.canonical).mp (original body),num,form,
      (allowed h body form 0 e.derive).mp ((ObserveFundEntry.accepted link 0 e.derive).mp ⟨t,ok⟩)⟩
  · intro req
    have body := layout h req
    obtain ⟨num,form,good⟩ := req.2.2.2
    exact (ObserveFundEntry.accepted (BankFundLinked.link body h sel form) 0 e.derive).mpr
      ((allowed h body form 0 e.derive).mpr good)

theorem refused : (¬ Request s p xs len e keys) ↔
    ∃ c v, ObserveSetup.entry p s = .err c v ∧ OwnerReceipt.visible s (ObserveSetup.entry p s) = s := by
  rw [← decision h sel]
  refine ⟨BankShape.rollback,?_⟩
  rintro ⟨_,_,err,_⟩ ⟨_,ok⟩
  rw [err] at ok
  contradiction

theorem reason (body : Body xs (receiver s p xs len)) (form : ObserveTerms.Form (args s p xs len) num)
    (err : ObserveSetup.entry p s = .err code t) :
    BankFundingRefusal.Refusal s (slots p xs len) num e (row s p xs 0) (row s p xs 1)
      (row s p xs 2) (row s p xs 3) (row s p xs 4) (row s p xs 5) (row s p xs 6) (row s p xs 7)
      (row s p xs 8) (args s p xs len) code t ∧ OwnerReceipt.visible s (ObserveSetup.entry p s) = s :=
  BankFundingRefusal.refused (BankFundLinked.link body h sel form) err

end Program.BankFundDecision
