import FlatDefaultDecision
import FlatDefaultRun

namespace Program.FlatDefaultBank
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open FlatDefaultRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open FlatDefaultWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open GovernInput (Frame)
open StartInput (Input)
open BankWire (message)
open FlatDefaultInput (Images identify)
open FlatDefaultData (Data Width)
open FlatDefaultSpace (Space)
open FlatDefaultWire (init run enter)
open AdlPermitLive (Clock stamp)
open GovernProof (Success)
variable {slot : Ptr} {ev : List Bytes}

open FlatDefaultInput (images initial)
open FlatDefaultData (inputs width)
open FlatDefaultPrepare (prepared)
open FlatDefaultReserve (finish)

/-- Standard serialized input, checked clock and responses only to reached
address and Token requests. The Token contract specifies ordinary classic
accounts and their authorization via the two respective signer tables. -/
structure Bank (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (rt : Runtime) (rows : List Row) : Prop where
  wire : Input s p len xs rt rows
  depth : 2856 ≤ s.stackSp.toNat
  high : s.stackSp.toNat ≤ STACK_MEM_HI.toNat
  aligned : s.stackSp.toNat % 8 = 0
  time : s.unixTimestamp.toBitVec.toInt = rt.now
  address : ∀ b : Bundle, rows = b.list → selected (message s p xs len) → distinct b = true →
    header rt b → FlatDefaultPrepare.Service s (slots p len xs) rt (message s p xs len) b
  payments : ∀ (b : Bundle) t, rows = b.list → selected (message s p xs len) →
    distinct b = true → init (slots p len xs) s = .ok () t →
    flat rt s.slot (message s p xs len) b → accounting b →
    FlatDefaultToken.Service (stamp t) (slots p len xs) b

abbrev Setup (rt : Runtime) (msg : Bytes) (b : Bundle) :=
  distinct b = true ∧ header rt b ∧ linkedRows rt msg b

structure Prepared (s t : SvmState) (q : Slots) (rt : Runtime) (msg : Bytes) (b : Bundle) : Prop where
  accepted : Setup rt msg b
  frame : Frame s (stamp t) 1704
  space : Space q b
  data : Data (stamp t) q msg b
  time : Clock t rt s.slot
  prior : Data t q msg b
  room : 40 < t.stackSp.toNat
  depth : 1152 ≤ (stamp t).stackSp.toNat
  high : (stamp t).stackSp.toNat ≤ STACK_MEM_HI.toNat
  token : flat rt s.slot msg b → accounting b → FlatDefaultToken.Service (stamp t) q b

theorem planned (h : Prepared s t q rt msg b) (sel : selected msg) :
    run q t = .ok () u ↔ flat rt s.slot msg b ∧ accounting b ∧ finish q b (stamp t) = .ok () u := by
  have wide := width h.accepted.2.1
  have clk := h.time
  have space := h.room
  rw [FlatDefaultOffer.checked h.prior wide sel clk space]
  apply and_congr_right
  intro eligible
  exact FlatDefaultReserve.proposed h.data wide eligible.2.2.1

variable (h : Bank s p len xs rt b.list) (sel : selected (message s p xs len))
include h sel

theorem test (diff : distinct b = true) :
    GovernCheck.Spec s (init (slots p len xs) s) 1664
      (header rt b ∧ linkedRows rt (message s p xs len) b) := by
  have im := images h.wire diff
  obtain ⟨lo,ix,_⟩ := BankLayout.instruction h.wire.bank.wire h.wire.bank.low
  exact prepared im (inputs im lo ix) sel (h.address b rfl sel diff)
    (Nat.le_trans (by decide : 1664 ≤ 2856) h.depth)

theorem checked (entry : init (slots p len xs) s = .ok () t) :
    Prepared s t (slots p len xs) rt (message s p xs len) b := by
  have receipt := entry
  rw [FlatDefaultPrepare.parts,bind_ok_iff,OwnerContext.one] at receipt
  obtain ⟨u,read,_⟩ := receipt
  rw [FlatDefaultHeader.read,bind_ok_iff,OwnerContext.one] at read
  obtain ⟨_,op,_⟩ := read
  have diff := initial h.wire op
  have prep := test h sel diff
  have fr := prep.frame _ entry
  have trace := fr.trace
  simp only [traceOf,Prod.mk.injEq] at trace
  have level := fr.level
  have depth := h.depth
  have clock : Clock t rt s.slot :=
    ⟨trace.2.1,by rw [trace.1];exact h.time,by have := h.aligned;omega,
      Nat.le_trans (by omega) h.wire.bank.low⟩
  have fc := (AdlPermitLive.readClock clock (by omega)).2.1
  have sz := fc.level
  have im := images h.wire diff
  obtain ⟨lo,ix,_⟩ := BankLayout.instruction h.wire.bank.wire h.wire.bank.low
  have data : Data t (slots p len xs) (message s p xs len) b := (inputs im lo ix).later fr
  exact ⟨⟨diff,prep.iff.mp ⟨_,entry⟩⟩,GovernInput.compose fr fc,FlatDefaultSpace.checked h.wire diff,
    data.later fc,clock,data,by omega,by omega,Nat.le_trans (by omega) h.high,h.payments b t rfl sel diff entry⟩

theorem start (ok : Setup rt (message s p xs len) b) :
    ∃ t, init (slots p len xs) s = .ok () t ∧
      Prepared s t (slots p len xs) rt (message s p xs len) b := by
  obtain ⟨t,entry⟩ := (test h sel ok.1).iff.mpr ok.2
  exact ⟨t,entry,checked h sel entry⟩

end Program.FlatDefaultBank
