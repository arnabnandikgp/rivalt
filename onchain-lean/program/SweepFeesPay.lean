import SweepFeesToken

namespace Program.SweepFeesPay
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
open SweepFeesToken (Service safe send Return)
open TopUpInsuranceCredit (credit finish bytes Reload)
open FundBuffer (Source)
open FundChunk (Chunk)
open SweepFeesEligible (load)
open SweepFeesFold (Ready)

structure Space (q : Slots) (b : Bundle) : Prop where
  dm : (keyPtr q.d).toNat+32 ≤ (dataPtr q.m).toNat
  mi : (dataPtr q.m).toNat+b.m.raw.data.length ≤ (dataPtr q.i).toNat
  iv : (dataPtr q.i).toNat+b.i.raw.data.length ≤ (keyPtr q.v).toNat
  vk : (keyPtr q.v).toNat+32 ≤ (dataPtr q.v).toNat
  vl : (dataPtr q.v).toNat+165 ≤ (dataPtr q.l).toNat
  lw : (dataPtr q.l).toNat+b.l.raw.data.length ≤ (keyPtr q.w).toNat
  wk : (keyPtr q.w).toNat+32 ≤ (dataPtr q.w).toNat
  wf : (dataPtr q.w).toNat+165 ≤ (dataPtr q.f).toNat
  fc : (dataPtr q.f).toNat+b.f.raw.data.length ≤ (dataPtr q.c0).toNat
  ab : (dataPtr q.c0).toNat+59 ≤ (dataPtr q.c1).toNat
  bc : (dataPtr q.c1).toNat+59 ≤ (dataPtr q.c2).toNat
  cd : (dataPtr q.c2).toNat+59 ≤ (dataPtr q.c3).toNat
  live : ∀ v ∈ CashPacket.views (views q.ins), AccWindow v

abbrev can (b : Bundle) := iseq b + 1 < 2^64
abbrev paid (b : Bundle) := token b ∧ physical b+payout b < 2^64 ∧ can b

def pay (q : Slots) (b : Bundle) := SweepFees.pay q.d q.i q.mint q.v q.x q.w q.tok (amount b)

theorem read (im : Balances s q b) (head : header rt b) :
    pay q b s = (do send q b;credit q.ins b.ins (amount b)) s := by
  obtain ⟨_,_,iw,vw,ww⟩ := widths head
  have a : s.readU64 (dataPtr q.i+76) = word b.i.raw 76 := OwnerRead.wordAt im.ins 76 (by omega)
  have z : s.readU64 (dataPtr q.v+64) = word b.v.raw 64 := OwnerRead.wordAt im.vault 64 (by omega)
  have r : s.readU64 (dataPtr q.w+64) = word b.w.raw 64 := OwnerRead.wordAt im.source 64 (by omega)
  rw [pay,SweepFees.pay,load,z,load,r,load,a,send,GovernRole.assoc]
  rfl

theorem reload (ins : Source s (dataPtr q.i) b.i.raw.data) (space : Space q b)
    (ret : Return s t q b) : Reload t q.ins b.ins (amount b) := by
  obtain ⟨_,_,iv,vk,vl,lw,wk,_⟩ := space
  refine ⟨FundEvent.move ins.image ?_,ret.vault,ret.source⟩
  intro j lo hi
  change _ < (dataPtr q.i).toNat+b.i.raw.data.length at hi
  refine ret.keep j (Nat.le_trans ins.above lo) ?_ ?_
  · change ¬ inSpanNat (dataPtr q.v) 165 j
    unfold inSpanNat;omega
  · change ¬ inSpanNat (dataPtr q.w) 165 j
    unfold inSpanNat;omega

theorem step (head : header rt b) (ok : accounting b) (r : Reload t q.ins b.ins (amount b)) :
    Spec t (credit q.ins b.ins (amount b)) (can b)
      (fun u => u = finish t q.ins b.ins (amount b)) := by
  have en : (amount b).toNat ≤ (TopUpInsuranceRule.wallet b.ins).toNat := by
    rw [SweepFeesMath.amountNat ok,TopUpInsuranceRule.wallet,wordNat]
    exact (SweepFeesMath.fit ok).2.1
  have op := TopUpInsuranceCredit.checked r head.1.2.2.1.2.2.1 head.2.1 en
  have yes : TopUpInsuranceRule.advances b.ins ↔ can b := by
    rw [TopUpInsuranceRule.advances,TopUpInsuranceRule.sequence,wordNat]
    rfl
  constructor
  · intro h
    exact ⟨_,op.trans (ite_eq_left (yes.mpr h))⟩
  · intro u run
    rw [op] at run
    split at run
    · rename_i h
      cases run
      exact ⟨yes.mp h,rfl⟩
    · contradiction

structure Output (s u : SvmState) (q : Slots) (b : Bundle) : Prop where
  receipt : ∃ t, Return s t q b ∧ Chunk t u (dataPtr q.i+76) 16 (bytes b.ins (amount b))
  insurance : BytesAt u (dataPtr q.i) (result b).i.raw.data

theorem checked (head : header rt b) (ok : accounting b) (bank : Service s q b)
    (im : Input s q b) (ready : Ready s q b) (space : Space q b) :
    Spec s (pay q b) (paid b) (fun t => Output s t q b) := by
  have eq := read ready.balances head
  have spec := SweepFeesToken.paid im head ok bank
  suffices receipt : Spec s (do send q b;credit q.ins b.ins (amount b)) (safe b ∧ can b)
      (fun t => Output s t q b) by
    refine ⟨?_,?_⟩
    · intro h
      rw [eq]
      exact receipt.complete ⟨⟨h.1,h.2.1⟩,h.2.2⟩
    · intro t run
      obtain ⟨⟨⟨tok,fit⟩,lev⟩,out⟩ := receipt.committed (eq.symm.trans run)
      exact ⟨⟨tok,fit,lev⟩,out⟩
  apply spec.seq
  intro t _ ret
  have re := reload ready.ins space ret
  apply (step head ok re).map Iff.rfl
  rintro _ _ rfl
  obtain ⟨chunk,image⟩ := TopUpInsuranceCredit.written re head.1.2.2.1.2.2.1
  exact ⟨⟨_,ret,chunk⟩,image⟩

end Program.SweepFeesPay
