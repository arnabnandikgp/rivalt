import FlatDefaultPackets

namespace Program.FlatDefaultToken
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
open CashPacket (Views Packet Staged layout invoke)
open LeanSVM.Verify.CpiInvokeAuto
open GovernInput (Frame)
open FlatDefaultData (Data Width)
open FlatDefaultSpace (Space)
open FlatDefaultPackets (Draw Refund Sent forward reverse returnPayment RefundInput)
open FundSpec (Spec)
open FlatDefaultSeedsTable (payout)

/-- Classic Token is asked to change two amount fields, keeping all
other account bytes. n is the cumulative movement out of insurance. -/
structure Transfer (s t : SvmState) (q : Slots) (b : Bundle) (n : Nat) : Prop where
  source : BytesAt t (dataPtr q.v) (put b.v.raw.data 64 (encode 8 (FlatDefaultRule.source b-n)))
  custody : BytesAt t (dataPtr q.w) (put b.w.raw.data 64 (encode 8 (FlatDefaultRule.custody b+n)))
  keep : ∀ p : Ptr, s.stackSp.toNat ≤ p.toNat →
    ¬inSpanNat (dataPtr q.v) b.v.raw.data.length p →
    ¬inSpanNat (dataPtr q.w) b.w.raw.data.length p → t.mem p = s.mem p

structure Called (s t : SvmState) (k : Nat) (call : CashEntry.Call)
    (signer : SvmState → Prop) : Prop where
  logs : t.logs = s.logs
  level : t.stackSp.toNat + k = s.stackSp.toNat
  calls : ∃ inv request, t.cpiTrace = s.cpiTrace ++ [inv] ∧ t.cpiCalls = s.cpiCalls ++ [request] ∧
    CashCall.Matches request call
  signed : ∃ u, signer u

abbrev Answer (s u : SvmState) (q : Slots) (b : Bundle) (x g : Ptr) (n : Nat) :=
  ((∃ z, sysInvokeSignedC x (x+104) 4 g 1 u = .ok 0 z) ↔ token b) ∧
    ∀ z, sysInvokeSignedC x (x+104) 4 g 1 u = .ok 0 z → Transfer s z q b n

/-- Both packets and the live signer tables must be established at the
invocations. This assumes a classic Token bank, including its rejection
of frozen accounts and wrong decimals. Refunds debit the same custody
vault credited by the first call. -/
structure Service (s : SvmState) (q : Slots) (b : Bundle) : Prop where
  first : ∀ u x, Draw s u x q b → Answer s u q b x (FlatDefaultSeedsTable.group s) (draw b)
  second : ∀ t u x, payout q b s = .ok () t → Transfer s t q b (draw b) →
    0 < refund b → Refund t u x q b → Answer t u q b x (CashSigner.group t) (net b)

abbrev Drawn (s t : SvmState) (q : Slots) (b : Bundle) :=
  Transfer s t q b (draw b) ∧
    Called s t 416 (pay b) (fun u => FlatDefaultSeedsTable.Signer u (FlatDefaultSeedsTable.group s) b)

abbrev Returned (s t : SvmState) (q : Slots) (b : Bundle) :=
  Transfer s t q b (net b) ∧
    Called s t 440 (repay b) (fun u => CashVaultSigner.Signer u (CashSigner.group s) b.d.raw)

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
    (room : 416 < s.stackSp.toNat) (hi : s.stackSp.toNat ≤ STACK_MEM_HI.toNat)
    (service : Service s q b) :
    Spec s (payout q b) (token b) (fun z => Drawn s z q b) := by
  obtain ⟨x,u,packet⟩ := FlatDefaultPackets.issue im w sp room hi
  exact receipt (FlatDefaultSeedsTable.frame (s:=s) (by omega) q) packet (service.first u x packet)

theorem returned (im : RefundInput t q b) (w : Width b) (sp : Space q b)
    (room : 440 < t.stackSp.toNat) (hi : t.stackSp.toNat ≤ STACK_MEM_HI.toNat)
    (service : Service s q b) (paid : payout q b s = .ok () t)
    (xfer : Transfer s t q b (draw b)) (due : 0 < refund b) :
    Spec t (returnPayment q b) (token b) (fun z => Returned t z q b) := by
  obtain ⟨x,u,packet⟩ := FlatDefaultPackets.refundIssued im w sp room hi
  exact receipt (CashSigner.frame (s:=t) (by omega) (dataPtr q.d)) packet
    (service.second t u x paid xfer due packet)

end Program.FlatDefaultToken
