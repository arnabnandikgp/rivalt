import SweepFeesDecision

namespace Program.SweepFeesBank
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open SweepFeesRule
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open SweepFeesWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open GovernInput (Frame keyAfter)
open BankSlot (Slot)
open StartInput (Input)
open BankTable (descriptor member)
open SweepFeesInit (Images identify)
open SweepFeesWire (witnesses init)
variable {i j m : Nat} {r : Row}
open BankWire (message)
open SweepFeesWire (suffix route run)
open SweepFeesInput (Originals)
open SweepFeesEffect (Written)
open GovernProof (Success)
variable {ev : List Bytes}
open SweepFeesDecision (rowsOf attempted projected enter suffixOk)
open SweepFeesInput (images original initial)
open SweepFeesLayout (launch)
open SweepFeesPrepare (prepared)
open SweepFeesSettle (Launch)

structure Stack (s : SvmState) : Prop where
  room : 1936 ≤ s.stackSp.toNat
  below : s.stackSp.toNat ≤ STACK_MEM_HI.toNat

/-- Standard serializer and runtime responses for reached address calls,
followed by a classic Token response to the one signed packet. No success,
address equality, account validity or availability of funds is assumed. -/
structure Bank (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (rt : Runtime) (rows : List Row) : Prop where
  wire : Input s p len xs rt rows
  stack : Stack s
  address : ∀ b : Bundle, rows = b.list → selected (message s p xs len) →
    Originals xs 11 → header rt b → SweepFeesPrepare.Service s (slots p len xs) rt b
  shards : ∀ (b : Bundle) t, rows = b.list → selected (message s p xs len) →
    distinct b = true → init (slots p len xs) s = .ok () t →
    SweepFeesFour.Service t (slots p len xs) rt b
  token : ∀ (b : Bundle) t u, rows = b.list → selected (message s p xs len) →
    distinct b = true → init (slots p len xs) s = .ok () t →
    witnesses (slots p len xs) t = .ok () u → SweepFeesRun.Bank u (slots p len xs) b

abbrev Setup (rt : Runtime) (b : Bundle) :=
  distinct b = true ∧ header rt b ∧ parents rt b ∧ counters rt b

structure Prepared (s u : SvmState) (q : Slots) (rt : Runtime) (b : Bundle) : Prop where
  accepted : Setup rt b
  frame : Frame s u 1224
  packet : Launch u q b
  token : SweepFeesRun.Bank u q b

variable (h : Bank s p len xs rt b.list) (sel : selected (message s p xs len))
include h sel

theorem checked (entry : init (slots p len xs) s = .ok () t) :
    Originals xs 11 ∧ header rt b ∧ parents rt b ∧ Frame s t 808 := by
  have receipt := entry
  rw [SweepFeesPrepare.parts,bind_ok_iff,OwnerContext.one] at receipt
  obtain ⟨u,op,_⟩ := receipt
  have first := initial h.wire op
  have room := h.stack.room
  have test := prepared (images h.wire first) (h.address b rfl sel first) (by omega)
  obtain ⟨hd,linked⟩ := test.iff.mp ⟨_,entry⟩
  exact ⟨first,hd,linked,test.frame _ entry⟩

theorem done (entry : init (slots p len xs) s = .ok () t)
    (prefixOp : witnesses (slots p len xs) t = .ok () u) :
    Prepared s u (slots p len xs) rt b := by
  obtain ⟨orig,hd,linked,fr⟩ := checked h sel entry
  have d := original h.wire orig fr prefixOp
  have room := h.stack.room
  have lv := fr.level
  have step := SweepFeesFour.checked (SweepFeesInput.four h.wire d fr)
    (h.shards b t rfl sel d entry) (by omega)
  obtain ⟨yes,next⟩ := step.committed prefixOp
  have final : Frame s u 1224 := GovernInput.compose fr next
  exact ⟨⟨d,hd,linked,yes⟩,final,launch h.wire d room h.stack.below final,
    h.token b t u rfl sel d entry prefixOp⟩

theorem start (ok : Setup rt b) :
    ∃ t u, init (slots p len xs) s = .ok () t ∧
      witnesses (slots p len xs) t = .ok () u ∧ Prepared s u (slots p len xs) rt b := by
  obtain ⟨d,hd,linked,cs⟩ := ok
  have orig := (SweepFeesAlias.distinct h.wire).mp d
  have first : Originals xs 11 := fun i lt => orig i (by omega)
  have room := h.stack.room
  have test := prepared (images h.wire first) (h.address b rfl sel first) (by omega)
  obtain ⟨t,op⟩ := test.iff.mpr ⟨hd,linked⟩
  have fr := test.frame _ op
  have lv := fr.level
  have step := SweepFeesFour.checked (SweepFeesInput.four h.wire d fr)
    (h.shards b t rfl sel d op) (by omega)
  obtain ⟨u,yes⟩ := step.complete cs
  exact ⟨t,u,op,yes,done h sel op yes⟩

end Program.SweepFeesBank
