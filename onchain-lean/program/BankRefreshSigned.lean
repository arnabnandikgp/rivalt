import BankRefreshWire
import BankMarkAccepted

namespace Program.BankRefreshSigned
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankWire ObserveMarkRoute BankObservationReceipt BankObservationComplete
open BankRefreshWire BankTrace Governance
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {lookup : Derive}

def Selector (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  8 ≤ len ∧ ((message s p xs len).take 8 = fiveTag ∨ (message s p xs len).take 8 = sixTag)

theorem width (h : BankObserved.Input s p xs len) (sel : Selector s p xs len) :
    (required s p xs = 5 ∧ (message s p xs len).take 8 = fiveTag) ∨
    (required s p xs = 6 ∧ (message s p xs len).take 8 = sixTag) := by
  have bytes := (BankLayout.instruction h.wire h.low).2.1
  have size : (message s p xs len).length = len.toNat := BankWire.length ..
  have wide : 8 ≤ len.toNat := UInt64.le_iff_toNat_le.mp sel.1
  rcases sel.2 with tag|tag
  · have word : s.readU64 (OwnerPair.message p xs) = 0x0869fde3bedaff60 :=
      (AccountImage.tagEq bytes (by omega) _).mpr tag
    exact .inl ⟨by rw [required,word];rfl,tag⟩
  · have word : s.readU64 (OwnerPair.message p xs) = 0xcc93e21ed8f19916 :=
      (AccountImage.tagEq bytes (by omega) _).mpr tag
    exact .inr ⟨by rw [required,word];rfl,tag⟩

theorem chosen (h : BankObserved.Input s p xs len) (sel : Selector s p xs len) :
    (required s p xs = 0 ∨ UInt64.ofNat xs.length = required s p xs) ↔
      BankObservationRequired.Selected xs (message s p xs len) := by
  have n : (UInt64.ofNat xs.length).toNat = xs.length := by
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt h.wire.lenLt64]
  rcases width h sel with ⟨eq,tag⟩|⟨eq,tag⟩
  · have size : UInt64.ofNat xs.length = 5 ↔ xs.length = 5 := by rw [← UInt64.toNat_inj,n];rfl
    simp only [eq,size,BankObservationRequired.Selected,tag,show (5:Ptr) ≠ 0 by decide,
      show fiveTag ≠ sixTag by decide,false_or,and_true,and_false,or_false]
  · have size : UInt64.ofNat xs.length = 6 ↔ xs.length = 6 := by rw [← UInt64.toNat_inj,n];rfl
    simp only [eq,size,BankObservationRequired.Selected,tag,show (6:Ptr) ≠ 0 by decide,
      show sixTag ≠ fiveTag by decide,false_or,and_true,and_false]

theorem correct (h : BankObserved.Input s p xs len)
    (sel : BankObservationRequired.Selected xs (message s p xs len)) :
    ObserveWire.entry p s = Observe.entry p s := by
  have wide := BankObservationRequired.width sel
  have valid : Selector s p xs len := ⟨wide,sel.imp And.right And.right⟩
  rw [route h.wire,ite_eq_left wide,ite_eq_left ((chosen h valid).mpr sel)]

variable (h : BankObservationRuntime.Runtime s p xs len e keys lookup)
    (sel : Selector s p xs len)
include h sel

theorem complete : Receipt s p xs len e keys lookup (ObserveWire.entry p s) := by
  by_cases ok : BankObservationRequired.Selected xs (message s p xs len)
  · rw [correct h.serialized ok]
    have n : xs.length = 5 ∨ xs.length = 6 := ok.imp And.left And.left
    exact receipt h ⟨by omega,by omega⟩
  have no : ¬ Request s p xs len e keys lookup := fun yes => ok yes.2.1
  rw [route h.serialized.wire,ite_eq_left sel.1,ite_eq_right (mt (chosen h.serialized sel).mp ok)]
  split
  · obtain ⟨_,_,err,quiet⟩ := rejected p (OwnerPair.program p xs len) (required s p xs) s
    rw [err]
    exact ⟨no,quiet,rfl⟩
  exact ⟨no,rfl,rfl⟩

theorem decision : (∃ t, ObserveWire.entry p s = .ok () t) ↔ Request s p xs len e keys lookup := by
  have claim := complete h sel
  cases eq : ObserveWire.entry p s with
  | err code v =>
    rw [eq] at claim
    exact ⟨by rintro ⟨_,bad⟩;contradiction,fun yes => (claim.1 yes).elim⟩
  | ok a v =>
    cases a
    rw [eq] at claim
    exact ⟨fun _ => claim.1,fun _ => ⟨v,rfl⟩⟩

theorem refused : (¬ Request s p xs len e keys lookup) ↔
    ∃ code scratch, ObserveWire.entry p s = .err code scratch ∧ traceOf scratch = traceOf s ∧
      OwnerReceipt.visible s (ObserveWire.entry p s) = s := by
  have claim := complete h sel
  cases eq : ObserveWire.entry p s with
  | ok a v =>
    cases a
    rw [eq] at claim
    exact ⟨fun no => (no claim.1).elim,by rintro ⟨_,_,bad,_⟩;contradiction⟩
  | err code v =>
    rw [eq] at claim
    exact ⟨fun _ => ⟨code,v,rfl,claim.2.1,rfl⟩,fun _ => claim.1⟩

open BankTable BankAuthority

theorem readback (ok : ObserveWire.entry p s = .ok () t) :
    BankMarkAccepted.Facts e (row s p xs 3) (row t p xs 3) ∧
    (xs.length = 6 → BankBoundary.Stored e (row s p xs 3) (row t p xs 3)
      (row s p xs 4) (row t p xs 4)) := by
  have chosen := ((decision h sel).mp ⟨_,ok⟩).2.1
  have n : xs.length = 5 ∨ xs.length = 6 := chosen.imp And.left And.left
  rw [correct h.serialized chosen] at ok
  exact ⟨BankMarkAccepted.facts h ⟨by omega,by omega⟩ ok,fun count => BankBoundaryReceipt.committed h count ok⟩

omit sel in
theorem classification (choice : BankObservationRequired.Selected xs (message s p xs len))
    (distinct : BankAlias.Distinct keys xs.length) (auth : BankObservationCodes.Admitted s p xs e lookup) :
    BankActivationResult.outcome (ObserveWire.entry p s) =
      BankObservationResult.expected e.clock (row s p xs 1) (row s p xs 2) (row s p xs 3)
        (row s p xs (xs.length-1)) := by
  rw [correct h.serialized choice]
  exact BankObservationCodes.classification h choice distinct auth

def HostReceipt (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (lookup : Derive) :=
  let d := row s p xs 0
  let m := row s p xs 1
  let st := row s p xs 2
  let a := row s p xs 3
  let b := row s p xs 4
  let f := row s p xs 5
  let r := row t p xs 3
  let input := if xs.length = 5 then [d,m,st,a,b] else [d,m,st,a,b,f]
  let output := if xs.length = 5 then [d,m,st,r,b] else [d,m,st,r,row t p xs 4,f]
  ∃ ev, Observation.dispatch e ObserveFeed.oracle lookup (message s p xs len) input =
      some (output,[ev]) ∧ traceOf t = traceOf (OwnerTriple.logged s [ev])

theorem host (ok : ObserveWire.entry p s = .ok () t) : HostReceipt s t p xs len e lookup := by
  have claim := complete h sel
  rw [ok] at claim
  obtain ⟨⟨_,pick,_,auth,_⟩,_,_,⟨ev,mark,log⟩,_,saved⟩ := claim
  refine ⟨ev,?_,log⟩
  rcases pick with ⟨n,tag⟩|⟨n,tag⟩
  · simp only [n,ite_true] at auth mark ⊢
    have eq := (ObserveMarkEntry.host ..).mpr ⟨auth,mark⟩
    unfold ObserveMarkEntry.Host at eq
    simp only [Observation.dispatch,tag,show fiveTag.take 8 = fiveTag by rfl] at eq ⊢
    exact eq
  · have neq : xs.length ≠ 5 := by omega
    simp only [neq,ite_false] at auth ⊢
    rw [n] at mark
    rw [saved n]
    have eq := (ObserveFundedEntry.host ..).mpr ⟨auth.1,auth.2,mark⟩
    unfold ObserveFundedEntry.Host at eq
    simp only [Observation.dispatch,tag,show sixTag.take 8 = sixTag by rfl] at eq ⊢
    exact eq

end Program.BankRefreshSigned
