import ReceiptFinalData
import ReceiptFinalSpace
import FlatDefaultToken
import ReceiptFinalReserve

namespace Program.ReceiptFinalToken
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open ReceiptFinalRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open ReceiptFinalWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open CashPacket (Views Packet Staged layout invoke)
open LeanSVM.Verify.CpiInvokeAuto
open GovernInput (Frame keyAfter)
open ReceiptFinalData (Data Width)
open ReceiptFinalSpace (Space)
open FundBuffer (Source)
variable {x : Ptr}

open FlatDefaultPackets (Sent)
open FlatDefaultToken (Called)
open FundSpec (Spec)
abbrev reverse (q : Slots) : Views := ⟨q.tok,q.w,q.mint,q.v,q.x⟩

def returnPayment (q : Slots) (b : Bundle) :=
  Cash.pay q.tok q.w q.mint q.v q.x (UInt64.ofNat (refund b)) (dataPtr q.d)

abbrev Refund (s u : SvmState) (x : Ptr) (q : Slots) (b : Bundle) :=
  Sent s u x (reverse q) (payment b) (CashSigner.group s)
    (returnPayment q b) (CashSigner.stage s (dataPtr q.d))
    (fun u => CashVaultSigner.Signer u (CashSigner.group s) b.d.raw)

theorem reverseLive (sp : Space q b) :
    ∀ a ∈ CashPacket.views (reverse q), AccWindow a := by
  intro a h
  simp only [CashPacket.views,List.mem_cons,List.not_mem_nil,or_false] at h
  rcases h with rfl|rfl|rfl|rfl
  · exact sp.window 8 (by decide)
  · exact sp.window 3 (by decide)
  · exact sp.window 5 (by decide)
  · exact sp.window 7 (by decide)

theorem refundIssued (im : Data s q msg b) (w : Width b) (sp : Space q b)
    (room : 440 < s.stackSp.toNat) (hi : s.stackSp.toNat ≤ STACK_MEM_HI.toNat) :
    ∃ x u, Refund s u x q b := by
  have fr := CashSigner.frame (s:=s) (by omega) (dataPtr q.d)
  have level := fr.level
  obtain ⟨x,u,step,packet,built⟩ := CashPacket.prepare (s := CashSigner.stage s (dataPtr q.d))
    (a:=reverse q) (UInt64.ofNat (refund b)) (CashSigner.group s) 1 (by omega) (by omega)
    (reverseLive sp)
  have keys := im.later fr
  have addr : CashCall.Addresses (CashSigner.stage s (dataPtr q.d)) (reverse q) (payment b) :=
    ⟨keys.tok.key,keys.w.key,keys.mint.key,keys.v.key,keys.x.key,rfl⟩
  have op : returnPayment q b s = Cash.issue q.tok q.w q.mint q.v q.x (UInt64.ofNat (refund b))
      (CashSigner.group s) 1 (CashSigner.stage s (dataPtr q.d)) :=
    CashSigner.pay s (SweepFeesSigner.keys q.cash.cash) _
  exact ⟨x,u,op.trans step,built,packet,SweepFeesSigner.signer (by omega)
    ⟨im.d.bytes,im.d.above⟩ w.d packet.record.above,CashCall.decoded packet addr rfl⟩

/-- Classic Token debits only custody and credits the historical insurance vault. -/
structure Transfer (s t : SvmState) (q : Slots) (b : Bundle) (n : Nat) : Prop where
  source : BytesAt t (dataPtr q.v) (put b.v.raw.data 64 (encode 8 (ReceiptFinalRule.source b+n)))
  custody : BytesAt t (dataPtr q.w) (put b.w.raw.data 64 (encode 8 (ReceiptFinalRule.custody b-n)))
  keep : ∀ p : Ptr, s.stackSp.toNat ≤ p.toNat →
    ¬inSpanNat (dataPtr q.v) b.v.raw.data.length p →
    ¬inSpanNat (dataPtr q.w) b.w.raw.data.length p → t.mem p = s.mem p

abbrev Answer (s u : SvmState) (q : Slots) (b : Bundle) (x g : Ptr) (n : Nat) :=
  ((∃ z, sysInvokeSignedC x (x+104) 4 g 1 u = .ok 0 z) ↔ token b) ∧
    ∀ z, sysInvokeSignedC x (x+104) 4 g 1 u = .ok 0 z → Transfer s z q b n

def Service (s : SvmState) (q : Slots) (b : Bundle) :=
  ∀ u x, Refund s u x q b → Answer s u q b x (CashSigner.group s) (refund b)

abbrev Returned (s t : SvmState) (q : Slots) (b : Bundle) :=
  Transfer s t q b (refund b) ∧
    Called s t 440 (payment b) (fun u => CashVaultSigner.Signer u (CashSigner.group s) b.d.raw)

theorem receipt {x g : Ptr} {amount k : Nat} {view : Views} {call : CashEntry.Call}
    {op : SolanaM Unit} {staged : SvmState} {signed : SvmState → Prop}
    (fr : Frame s staged k)
    (e : Sent s u x view call g op staged signed)
    (answer : Answer s u q b x g amount) :
    Spec s op (token b) (fun z => Transfer s z q b amount ∧ Called s z (k+344) call signed) := by
  constructor
  · intro tok
    obtain ⟨z,run⟩ := answer.1.mpr tok
    refine ⟨z,?_⟩
    rw [e.opEq]
    simp only [invoke,Bind.bind,SolanaM.bind,run]
    rfl
  · intro z ok
    rw [e.opEq] at ok
    have reply := CashCall.syscall ok
    obtain ⟨calls,trace,logs,sp,_⟩ := CashCall.trace view ok
    have same := e.packet.trace.trans fr.trace
    simp only [traceOf,Prod.mk.injEq] at same
    rw [same.2.2.2.2.1] at calls
    rw [same.2.2.2.1] at trace
    rw [e.packet.frame.sp] at sp
    have sz := e.packet.size
    have level := fr.level
    exact ⟨answer.1.mp ⟨_,reply⟩,answer.2 _ reply,logs.trans same.2.2.1,
      by rw [sp,Nat.add_comm k,← Nat.add_assoc,sz,level],⟨_,_,trace,calls,e.matchCall z⟩,u,e.signer⟩

theorem sent (im : Data s q msg b) (w : Width b) (sp : Space q b)
    (room : 440 < s.stackSp.toNat) (hi : s.stackSp.toNat ≤ STACK_MEM_HI.toNat)
    (service : Service s q b) :
    Spec s (returnPayment q b) (token b) (fun z => Returned s z q b) := by
  obtain ⟨x,u,packet⟩ := refundIssued im w sp room hi
  exact receipt (CashSigner.frame (s:=s) (by omega) (dataPtr q.d)) packet (service u x packet)

end Program.ReceiptFinalToken
