import TopUpInsuranceEffect

namespace Program.TopUpInsuranceMove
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
open TopUpInsuranceToken (issue Return Stack Bank)
open TopUpInsuranceEffect (Written tail credited)
open TopUpInsuranceAddress (inputs)
open CollectSequence (bind)

abbrev test (b : Bundle) (n : Ptr) := TopUpInsurance.limit (physical b) (funded b) n

theorem limit (b : Bundle) (n : Ptr) (s : SvmState) :
    FundSpec.Spec s (test b n) (limits b n) (fun t => t = s) :=
  ⟨fun h => ⟨s,TopUpInsuranceCredit.limit.mpr ⟨h,rfl⟩⟩,fun ok => TopUpInsuranceCredit.limit.mp ok⟩

theorem read (im : Images s q rt b) (hd : header rt b) (fr : Frame s t 464) :
    move q n t = (do test b n; issue q n; tail q b n : SolanaM Unit) t := by
  have a := (inputs im).later fr
  have v := hd.2.2.2.2.2.2.1.2.2.1
  have w := hd.2.2.2.2.2.2.2.2.2.1
  have i := hd.2.1.2.2.1.2.2.1
  have vault : loadU64 (dataPtr q.vault) 64 t = .ok (physical b) t :=
    congrArg (fun x => SvmStep.ok x t)
      (OwnerRead.wordAt (raw:=b.vault.raw) a.vault.bytes 64 (by omega))
  have src : loadU64 (dataPtr q.source) 64 t = .ok (wallet b) t :=
    congrArg (fun x => SvmStep.ok x t)
      (OwnerRead.wordAt (raw:=b.source.raw) a.source.bytes 64 (by omega))
  have ledger : loadU64 (dataPtr q.ins) 76 t = .ok (funded b) t :=
    congrArg (fun x => SvmStep.ok x t)
      (OwnerRead.wordAt (raw:=b.ins.raw) a.ins.bytes 76 (by omega))
  rw [move,TopUpInsurance.transfer,bind vault,bind src,bind ledger]

structure Ready (s t : SvmState) (q : Slots) (rt : StartRule.Runtime) (b : Bundle) (n : Ptr) : Prop where
  images : Images s q rt b
  header : TopUpInsuranceRule.header rt b
  stack : Stack s
  space : Space q b
  frame : Frame s t 464
  identified : identify q (resolve s q) s = .ok () t
  token : Bank s q b n

variable (h : Ready s t q rt b n)
include h

theorem transfer : FundSpec.Spec t (move q n) (limits b n ∧ pays b n ∧ advances b)
    (fun post => Written s post q b n) := by
  have run : FundSpec.Spec t (do test b n; issue q n; tail q b n)
      (limits b n ∧ pays b n ∧ advances b) (fun post => Written s post q b n) := by
    refine (limit b n t).seq ?_
    rintro _ allowed rfl
    refine (TopUpInsuranceToken.transfer h.images h.stack h.space h.frame h.identified allowed h.token).seq ?_
    exact fun _ paid ret => credited h.images h.header h.space ret paid
  have eq := read (n:=n) h.images h.header h.frame
  exact ⟨fun ok => by rw [eq];exact run.complete ok,fun op => run.committed (eq.symm.trans op)⟩

/-- A late exhaustion still tried the authorized token transfer. It
cannot publish the provisional insurance balance or a success event. -/
theorem exhausted (allowed : limits b n) (paid : pays b n) (done : ¬ advances b) :
    ∃ z, issue q n t = .ok () z ∧ Return s z q b n ∧
      move q n t = .err 6010 (provisional z q b n) ∧
      OwnerReceipt.visible s (move q n t) = s ∧ (provisional z q b n).logs = s.logs := by
  have token := TopUpInsuranceToken.transfer h.images h.stack h.space h.frame h.identified allowed h.token
  obtain ⟨z,call⟩ := token.complete paid
  have ret := (token.committed call).2
  have reload := TopUpInsuranceToken.reload h.images h.space ret.toPayment
  have credit := TopUpInsuranceCredit.checked reload h.header.2.1.2.2.1.2.2.1 h.header.2.2 paid.2.2.1
  rw [ite_eq_right done] at credit
  have gate : test b n t = .ok () t := TopUpInsuranceCredit.limit.mpr ⟨allowed,rfl⟩
  rw [read h.images h.header h.frame,bind gate,bind call,tail,CollectSequence.refused credit]
  exact ⟨z,call,ret,rfl,rfl,ret.logs⟩

theorem declined (allowed : limits b n) (no : ¬pays b n) :
    ∃ fault failed, issue q n t = .err fault failed ∧
      move q n t = .err fault failed ∧ OwnerReceipt.visible s (move q n t) = s := by
  have token := TopUpInsuranceToken.transfer h.images h.stack h.space h.frame h.identified allowed h.token
  have gate : test b n t = .ok () t := TopUpInsuranceCredit.limit.mpr ⟨allowed,rfl⟩
  rw [read h.images h.header h.frame,bind gate]
  cases op : issue q n t with
  | ok a z => cases a;exact False.elim (no (token.committed op).1)
  | err c z =>
    exact ⟨c,z,rfl,by rw [CollectSequence.refused op],by rw [CollectSequence.refused op];rfl⟩

end Program.TopUpInsuranceMove
