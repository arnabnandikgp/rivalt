import SweepFeesVault

namespace Program.SweepFeesPrepare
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
open GovernCheck (Spec combine asSpec target)
open JournalOpenSpace (Parent)
open OwnerScratch
variable {r owner : Row} {a k l m d : Ptr} {x : Key}
open SweepFeesInit (Images identify headerChecked)
open TopUpInsuranceAddress (Inputs base fund)
open SweepFeesWire (init)
open BankSlot (Slot)

theorem inputs (im : Images s q rt b) : Inputs s q.ins q.a b.ins :=
  ⟨⟨im.parents.domain.info.address,im.parents.domain.data,
      Nat.le_trans im.parents.low im.parents.domain.high⟩,
   ⟨im.parents.market.info.address,im.parents.market.data,
      Nat.le_trans im.parents.low im.parents.market.high⟩,
   ⟨im.parents.ins.info.address,im.parents.ins.data,Nat.le_trans im.parents.low im.parents.ins.high⟩,
   im.tokens.mint.info.address,im.a.info.address,im.x.info.address,
   ⟨im.tokens.vault.info.address,im.tokens.vault.data,Nat.le_trans im.parents.low im.tokens.vault.high⟩,
   ⟨im.tokens.source.info.address,im.tokens.source.data,Nat.le_trans im.parents.low im.tokens.source.high⟩⟩

def check (q : Slots) : SolanaM Unit := do
  base q.ins
  fund q.ins q.a
  SweepFees.ledger q.d q.l q.pid
  SweepFees.vault q.d q.mint q.x q.w q.pid
  SweepFees.fees q.m q.f q.pid
  TopUpInsurance.accounts q.ins.g q.ins.mint q.a q.ins.vault q.ins.source

theorem parts : init q = (do identify q;check q) := by
  simp only [init,SweepFees.prepare,check,identify,base,fund,GovernRole.assoc]
  rfl

structure Service (s : SvmState) (q : Slots) (rt : Runtime) (b : Bundle) : Prop where
  reserve : TopUpInsuranceAddress.Service s q.ins q.a rt b.ins
  ledger : ∀ t u, base q.ins s = .ok () t → fund q.ins q.a t = .ok () u →
    CashLedgerGate.answer u q.l q.d q.pid = rt.env.derive (cashSeeds b)
  vault : ∀ t u v, base q.ins s = .ok () t → fund q.ins q.a t = .ok () u →
    SweepFees.ledger q.d q.l q.pid u = .ok () v → SweepFeesVault.Service v q rt b
  fee : ∀ t u v w, base q.ins s = .ok () t → fund q.ins q.a t = .ok () u →
    SweepFees.ledger q.d q.l q.pid u = .ok () v →
    SweepFees.vault q.d q.mint q.x q.w q.pid v = .ok () w →
    ActivateLaneKey.result w q.m q.f q.pid false = rt.env.derive (marketSeeds b)

set_option maxHeartbeats 500000 in
theorem derived (im : Images s q rt b) (head : header rt b)
    (service : Service s q rt b) (room : 808 ≤ s.stackSp.toNat) :
    Spec s (check q s) 808 (parents rt b) := by
  have ledger : Parent s q.l b.l := ⟨im.l.info.address,im.l.data,Nat.le_trans im.parents.low im.l.high⟩
  have fees : Parent s q.f b.f := ⟨im.f.info.address,im.f.data,Nat.le_trans im.parents.low im.f.high⟩
  have records := inputs im
  unfold check parents
  refine combine (b:=632) (TopUpInsuranceAddress.checked records head.1 service.reserve.base (by omega)) ?_
  intro t c fc
  have lt := fc.level
  have two := records.later fc
  refine combine (b:=344) (TopUpInsuranceAddress.reserveChecked two head.1
    (service.reserve.fund t c) (by omega)) ?_
  intro u d fd
  have lu := fd.level
  have three := two.later fd
  refine combine (b:=240) (SweepFeesAddress.cashChecked
    ((ledger.later fc).later fd) three.domain.key head.2.2.1.2.2.1
    (by omega) (service.ledger t u c d)) ?_
  intro v e fe
  have lv := fe.level
  have four := three.later fe
  refine combine (b:=112) (SweepFeesVault.checked four.domain head.1.1.2.2.1 four.g four.source.key
    (by omega) (service.vault t u v c d e)) ?_
  intro w f ff
  have lw := ff.level
  have five := four.later ff
  refine combine (b:=0) (SweepFeesAddress.feeChecked
    ((((fees.later fc).later fd).later fe).later ff)
    five.market.key head.2.2.2.2.1.2.2.1 (by omega) (service.fee t u v w c d e f)) ?_
  intro _ _ fg
  exact asSpec (TopUpInsuranceAddress.accountsChecked (five.later fg) head.2.1)

theorem prepared (im : Images s q rt b) (service : header rt b → Service s q rt b)
    (room : 808 ≤ s.stackSp.toNat) : Spec s (init q s) 808 (header rt b ∧ parents rt b) := by
  rw [parts]
  refine combine (a:=0) (b:=808) (asSpec (fun _ => headerChecked im)) ?_
  intro t op _
  obtain ⟨hd,rfl⟩ := (headerChecked im).mp op
  exact derived im hd (service hd) room

end Program.SweepFeesPrepare
