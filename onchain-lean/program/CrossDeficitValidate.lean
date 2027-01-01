import CrossDeficitInput
import CrossDeficitCounters

namespace Program.CrossDeficitValidate
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open Governance (field asBytes)
open AccountView (keyPtr dataPtr)
open StartRule (Runtime)
open OrderRule (Row)
open AdlPermitRule (pda linked current address)
open MarketReservesRule (typed)
open CrossDeficitRule
variable {rt : Runtime} {slot : UInt64} {b : Bundle} {ix : Bytes} {rest : List Row}
    {xs ys : List Item} {x : Item}
open BankSlot (Slot)
open CollectSequence (bind)
open AdlPermitHeader (view)
open CrossDeficitWire (Slots)
variable {s t u : SvmState} {p len : Ptr} {q : Slots}
open JournalOpenSpace (Parent)
open GovernInput (Frame)
open CrossDeficitHeader (Images)
open CrossDeficitSeeds CrossDeficitFields
open GovernLookup (domainResult)
open GovernCheck (Spec combine asSpec)
open CrossDeficitWire (slots)
open BankTable (descriptor member)
open StartInput (Input)
open MarketReservesInput (Fresh fresh)
variable {ds : List SerializedAccSpec}
open CrossDeficitInput (headers separate countEq image)
open CrossDeficitParents (Services)
open CrossDeficitRemaining (allowed)
open BankWire (message)

def tail (q : Slots) (n : Ptr) : SolanaM Unit := do
  SolanaM.require (n <= 64) 6011
  CrossDeficitAccounts.remaining q.first n
  CrossDeficitAccounts.checkStep (dataPtr q.margin) (dataPtr q.session) q.ix

abbrev validate (q : Slots) (n : Ptr) :=
  CrossDeficitAccounts.validate q.domain q.margin q.session q.pid q.first n q.ix

theorem parts (q : Slots) (n : Ptr) : validate q n = (do
    headers q
    CrossDeficitParents.run q
    tail q n : SolanaM Unit) := by
  simp only [validate,CrossDeficitAccounts.validate,CrossDeficitParents.run,GovernRole.assoc]
  rfl

abbrev check (rt : Runtime) (b : Bundle) (ds : List SerializedAccSpec) (rest : List Row) (ix : Bytes) :=
  (separate b ∧ header rt b) ∧ parents rt b ∧ rest.length ≤ 64 ∧
    allowed ds 3 rest.length ∧ guardStep b ix

def suffix (ds : List SerializedAccSpec) := UInt64.ofNat ds.length - 3

variable (h : Input s p len ds rt (rows b rest))
include h

theorem size : (suffix ds).toNat = rest.length := by
  have := h.bank.wire.lenLt64
  have := countEq h
  rw [suffix,UInt64.toNat_sub_of_le]
  · rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega : ds.length < 2^64)]
    change ds.length-3 = _
    omega
  · rw [UInt64.le_iff_toNat_le,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
    change 3 ≤ ds.length
    exact CrossDeficitInput.many h

theorem tailTest (im : Data s (slots p ds len) b) (w : Width b)
    (fr : Frame s t 304) (wide : 24 ≤ len.toNat) (u : SvmState) :
    tail (slots p ds len) (suffix ds) t = .ok () u ↔
      (rest.length ≤ 64 ∧ allowed ds 3 rest.length ∧
       guardStep b (message s p ds len)) ∧ u = t := by
  obtain ⟨lo,bytes,_⟩ := BankLayout.instruction h.bank.wire h.bank.low
  have msg := OwnerScratch.keepInput bytes lo (GovernInput.below fr)
  have after := im.later fr
  have input : CrossDeficitCounters.Input t (dataPtr (accPtr p ds 1)) (dataPtr (accPtr p ds 2)) b :=
    ⟨after.ma.bytes,after.sess.bytes,w.ma,w.sess⟩
  have request := CrossDeficitCounters.request (t:=u) input msg (by rw [message,BankWire.length];exact wide)
  have amount := size h
  rw [tail,bind_ok_iff,OwnerContext.one]
  simp only [require_ok_iff,decide_eq_true_eq,UInt64.le_iff_toNat_le,amount,and_assoc,exists_and_left,
    exists_eq_left,show (64:Ptr).toNat = 64 by rfl]
  rw [bind_ok_iff,OwnerContext.one]
  change _ ∧ (∃ v, CrossDeficitAccounts.remaining (accPtr p ds 3) (suffix ds) t = .ok () v ∧
    CrossDeficitAccounts.checkStep (dataPtr (accPtr p ds 1)) (dataPtr (accPtr p ds 2))
      (OwnerPair.message p ds) v = .ok () u) ↔ _
  simp only [CrossDeficitRemaining.scan h.bank fr (Nat.le_of_eq (countEq h)) amount,
    and_assoc,exists_and_left,exists_eq_left,request]

theorem accepted (address : separate b ∧ header rt b → Services s (slots p ds len) rt b)
    (wide : 24 ≤ len.toNat) (room : 304 ≤ s.stackSp.toNat) :
    Spec s (validate (slots p ds len) (suffix ds) s) 304
      (check rt b ds rest (message s p ds len)) := by
  rw [parts]
  by_cases ok : separate b ∧ header rt b
  · have im := (image h ok.1).2.1
    have w := width ok.2
    have spec := CrossDeficitParents.accepted im w (address ok) room
    exact GovernCheck.before (fun _ => CrossDeficitInput.accepted h)
      (combine spec (b:=0) fun _ _ fr => asSpec (tailTest h im w fr wide))
  · constructor
    · constructor
      · rintro ⟨u,passed⟩
        obtain ⟨⟨⟩,_,start,_⟩ := (bind_ok_iff ..).mp passed
        exact (ok ((CrossDeficitInput.accepted h).mp start).1).elim
      · exact fun yes => (ok yes.1).elim
    · intro u passed
      obtain ⟨⟨⟩,_,start,_⟩ := (bind_ok_iff ..).mp passed
      exact (ok ((CrossDeficitInput.accepted h).mp start).1).elim

end Program.CrossDeficitValidate
