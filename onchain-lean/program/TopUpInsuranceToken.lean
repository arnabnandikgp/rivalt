import TopUpInsuranceInput
import TopUpInsuranceCredit
import TopUpInsuranceAddress

namespace Program.TopUpInsuranceToken
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open TopUpInsuranceRule
variable {s t u z post : SvmState} {p len n pid : Ptr} {xs : List SerializedAccSpec}
    {rt : StartRule.Runtime} {b : Bundle} {rest input out : List Row} {msg : Bytes}
open TopUpInsuranceWire (Slots resolve identify move)
open TopUpInsuranceInput (Space views)
open TopUpInsuranceHeader (Images)
open TopUpInsuranceCredit (Reload credit provisional finish)
open GovernInput (Frame keyAfter)
variable {q : Slots} {x : Ptr}
open LeanSVM.Verify.CpiInvokeAuto
open CashPacket (Packet Staged invoke layout)

/-- External contract only for the ordinary classic Token transfer. It
gives the two balances, no permission to mutate the insurance ledger. -/
structure Payment (s z : SvmState) (q : Slots) (b : Bundle) (n : Ptr) : Prop where
  vault : BytesAt z (dataPtr q.vault) (result b n).vault.raw.data
  source : BytesAt z (dataPtr q.source) (result b n).source.raw.data
  keep : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat →
    ¬inSpanNat (dataPtr q.vault) 165 j → ¬inSpanNat (dataPtr q.source) 165 j →
      z.mem j = s.mem j

def Arrives (u : SvmState) (q : Slots) (b : Bundle) (n x : Ptr) :=
  CashCall.Matches (cpiCallOf u.mem u.mem ((layout (views q) x 0 0).call.inv u)) (request b n)

structure Bank (s : SvmState) (q : Slots) (b : Bundle) (n : Ptr) : Prop where
  answer : ∀ t u x, identify q (resolve s q) s = .ok () t →
    limits b n → Staged t u (views q) n 0 0 x → Arrives u q b n x →
    ((∃ z, sysInvokeSignedC x (x+104) 4 0 0 u = .ok 0 z) ↔ pays b n) ∧
    ∀ z, sysInvokeSignedC x (x+104) 4 0 0 u = .ok 0 z → Payment s z q b n

structure Stack (s : SvmState) : Prop where
  room : 1048 < s.stackSp.toNat
  below : s.stackSp.toNat ≤ STACK_MEM_HI.toNat
  aligned : s.stackSp.toNat % 8 = 0

abbrev issue (q : Slots) (n : Ptr) := Cash.issue q.token q.source q.mint q.vault q.g n 0 0

structure Return (s z : SvmState) (q : Slots) (b : Bundle) (n : Ptr) : Prop
    extends Payment s z q b n where
  clock : z.slot = s.slot
  level : z.stackSp.toNat ≤ s.stackSp.toNat
  event : EventBuffer.Layout z
  logs : z.logs = s.logs
  calls : ∃ inv call, z.cpiTrace = s.cpiTrace ++ [inv] ∧ z.cpiCalls = s.cpiCalls ++ [call] ∧
    CashCall.Matches call (request b n)

theorem addresses (im : Images s q rt b) (fr : Frame s t 464) (n : Ptr) :
    CashCall.Addresses t (views q) (request b n) :=
  ⟨keyAfter im.token.info.address fr,keyAfter im.source.info.address fr,
    keyAfter im.mint.info.address fr,keyAfter im.vault.info.address fr,keyAfter im.g.info.address fr,rfl⟩

theorem returned (im : Images s q rt b) (stack : Stack s)
    (fr : Frame s t 464) (packet : Packet t u (views q) n 0 0 x)
    (ok : invoke x 0 0 u = .ok () z) (paid : Payment s z q b n) :
    Return s z q b n := by
  obtain ⟨calls,trace,logs,sp,clock⟩ := CashCall.trace (views q) ok
  have same := packet.trace.trans fr.trace
  simp only [traceOf,Prod.mk.injEq] at same
  rw [same.2.2.2.2.1] at calls
  rw [same.2.2.2.1] at trace
  rw [packet.frame.sp] at sp
  have level := fr.level
  have size := packet.size
  have align := stack.aligned
  have room := stack.room
  have low := im.low
  have hit := CashCall.decoded packet (addresses im fr n) rfl z
  refine ⟨paid,clock.trans same.2.1,?_,⟨?_,?_,?_⟩,logs.trans same.2.2.1,_,_,trace,calls,hit⟩
  all_goals rw [sp];omega

theorem prepared (im : Images s q rt b) (stack : Stack s) (space : Space q b)
    (fr : Frame s t 464) (n : Ptr) :
    ∃ x u, issue q n t = invoke x 0 0 u ∧ Packet t u (views q) n 0 0 x ∧
      Staged t u (views q) n 0 0 x ∧ Arrives u q b n x := by
  have level := fr.level
  obtain ⟨room,hi,_⟩ := stack
  obtain ⟨x,u,op,packet,staged⟩ :=
    CashPacket.prepare (s:=t) (a:=views q) n 0 0 (by omega) (by omega) space.live
  exact ⟨x,u,op,packet,staged,CashCall.decoded packet (addresses im fr n) rfl u⟩

theorem transfer (im : Images s q rt b) (stack : Stack s) (space : Space q b)
    (fr : Frame s t 464) (op : identify q (resolve s q) s = .ok () t) (safe : limits b n)
    (bank : Bank s q b n) :
    FundSpec.Spec t (issue q n) (pays b n) (fun z => Return s z q b n) := by
  obtain ⟨x,u,send,packet,staged,hit⟩ := prepared im stack space fr n
  obtain ⟨valid,accept⟩ := bank.answer t u x op safe staged hit
  constructor
  · intro pay
    obtain ⟨z,call⟩ := valid.mpr pay
    refine ⟨z,?_⟩
    rw [send]
    simp only [invoke,Bind.bind,SolanaM.bind,call]
    rfl
  · intro z ok
    rw [send] at ok
    have run := CashCall.syscall ok
    exact ⟨valid.mp ⟨_,run⟩,returned im stack fr packet ok (accept _ run)⟩

theorem reload (im : Images s q rt b) (space : Space q b) (pay : Payment s z q b n) :
    Reload z q b n := by
  have high := Nat.le_trans im.low im.ins.high
  obtain ⟨_,_,iv,v,w,_⟩ := space
  refine ⟨FundEvent.move im.ins.data ?_,pay.vault,pay.source⟩
  intro j lo hi
  exact pay.keep j (Nat.le_trans high lo) (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)

end Program.TopUpInsuranceToken
