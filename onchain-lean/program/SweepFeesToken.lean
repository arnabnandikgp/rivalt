import SweepFeesSigner

namespace Program.SweepFeesToken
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
open SweepFeesMath (plus minus before able)
open LaneEndSigns (wordNat)
open SweepFeesClassify (Balances widths)
open TopUpInsuranceInput (views)
open TopUpInsuranceToken (Payment)
open GovernInput (Frame keyAfter)
open LeanSVM.Verify.CpiInvokeAuto
open CashPacket (Packet Staged invoke layout)
open CashSigner (group stage)
variable {x : Ptr}
open SweepFeesSigner (Input transfer beginAt actual Sent)
open FundSpec (Spec)

abbrev headroom (b : Bundle) := physical b+payout b < 2^64
abbrev safe (b : Bundle) := token b ∧ headroom b

/-- External classic Token contract only at the reached TransferChecked
packet. When two synthetic balances would exceed the physical supply
bound, the clearing program itself still checks destination headroom
after the call. That refusal needs no assumption on Token's response. -/
structure Service (s : SvmState) (q : Slots) (b : Bundle) : Prop where
  answer : headroom b → ∀ u x,
    Staged (beginAt s q) u (views q.ins) (amount b) (group s) 1 x →
    CashVaultSigner.Signer u (group s) b.d.raw →
    CashCall.Matches (cpiCallOf u.mem u.mem (actual s u q x)) (call b) →
    ((∃ z, sysInvokeSignedC x (x+104) 4 (group s) 1 u = .ok 0 z) ↔ token b) ∧
    ∀ z, sysInvokeSignedC x (x+104) 4 (group s) 1 u = .ok 0 z →
      Payment s z q.ins b.ins (amount b)

structure Trace (s t : SvmState) (b : Bundle) : Prop where
  logs : t.logs = s.logs
  calls : ∃ inv request, t.cpiTrace = s.cpiTrace ++ [inv] ∧ t.cpiCalls = s.cpiCalls ++ [request] ∧
    CashCall.Matches request (call b)
  signer : ∃ u, CashVaultSigner.Signer u (group s) b.d.raw

structure Return (s t : SvmState) (q : Slots) (b : Bundle) : Prop
    extends Payment s t q.ins b.ins (amount b), Trace s t b where
  level : t.stackSp.toNat + 440 = s.stackSp.toNat

theorem returned (im : Input s q b) (h : Sent s u q b x)
    (op : invoke x (group s) 1 u = .ok () t) (paid : Payment s t q.ins b.ins (amount b)) :
    Return s t q b := by
  obtain ⟨calls,trace,logs,sp,_⟩ := CashCall.trace (views q.ins) op
  have room := im.room
  have fr : Frame s (beginAt s q) 96 := CashSigner.frame (by omega) _
  have same := h.packet.trace.trans fr.trace
  simp only [traceOf,Prod.mk.injEq] at same
  rw [same.2.2.2.2.1] at calls
  rw [same.2.2.2.1] at trace
  rw [h.packet.frame.sp] at sp
  have sz := h.packet.size
  have level := fr.level
  exact ⟨paid,⟨logs.trans same.2.2.1,⟨_,_,trace,calls,h.matched t⟩,u,h.signed⟩,by rw [sp];omega⟩

def guard (b : Bundle) :=
  SolanaM.require (amount b <= 0xffffffffffffffff-word b.v.raw 64) 6013

theorem checked (ok : accounting b) : guard b s = .ok () t ↔ headroom b ∧ t = s := by
  have fit := (word b.v.raw 64).toNat_lt
  rw [guard,require_ok_iff,decide_eq_true_eq,UInt64.le_iff_toNat_le,
    minus (by change _ ≤ 18446744073709551615;omega),SweepFeesMath.amountNat ok,
    show (0xffffffffffffffff:Ptr).toNat = 18446744073709551615 by rfl,wordNat]
  rw [wordNat] at fit
  unfold headroom physical
  exact and_congr_left (fun _ => by omega)

def send (q : Slots) (b : Bundle) : SolanaM Unit := do
  transfer q b
  guard b

theorem paid (im : Input s q b) (head : header rt b) (ok : accounting b)
    (bank : Service s q b) :
    Spec s (send q b) (safe b) (fun t => Return s t q b) := by
  obtain ⟨x,u,h⟩ := SweepFeesSigner.send im head.1.1.2.2.1
  have reply (fit : headroom b) := bank.answer fit u x h.dispatch h.signed (h.matched u)
  constructor
  · rintro ⟨accept,fit⟩
    obtain ⟨z,run⟩ := (reply fit).1.mpr accept
    have op : transfer q b s = .ok () z := by
      rw [h.op]
      simp only [invoke,Bind.bind,SolanaM.bind,run]
      rfl
    exact ⟨_,(bind_ok_iff ..).mpr ⟨(),_,op,(checked ok).mpr ⟨fit,rfl⟩⟩⟩
  · intro z run
    obtain ⟨⟨⟩,_,op,test⟩ := (bind_ok_iff ..).mp run
    obtain ⟨fit,rfl⟩ := (checked ok).mp test
    rw [h.op] at op
    have res := CashCall.syscall op
    exact ⟨⟨(reply fit).1.mp ⟨_,res⟩,fit⟩,returned im h op ((reply fit).2 _ res)⟩

end Program.SweepFeesToken
