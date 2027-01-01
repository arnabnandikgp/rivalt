import MarketReservesFrame

namespace Program.MarketReservesAccount
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open MarketReservesRule (Bundle Bumps)
open MarketReservesWire (Slots slots)
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (asBytes)
variable {s t u v w : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {b : Bundle}
    {rt : StartRule.Runtime} {rest : List Row} {q : Slots} {k : Bumps}
open MarketReservesSpace (Layout)
open MarketReservesFrame (Window Record)
open MarketReservesFunds (Paid)
open MarketReservesRule (price vault)
open MarketReservesHeader (Images)
open JournalOpenSpace (Between Parent)
open CreateBank (funds)
variable {i f : SvmState}

def credit (rt : StartRule.Runtime) (r : Row) (n : Nat) := price rt r n + r.funds.toNat

structure Allocations (s : SvmState) (q : Slots) (rt : StartRule.Runtime) (b : Bundle) : Prop where
  vault : Record s q.vault CreateDomainToken.classic 165 (credit rt b.vault 165) (vault b)
  ins : Record s q.ins rt.env.program 92 (credit rt b.ins 92) (Creation.zeros 92)
  fees : Record s q.fees rt.env.program 69 (credit rt b.fees 69) (Creation.zeros 69)
  pool : Record s q.pool rt.env.program 88 (credit rt b.pool 88) (Creation.zeros 88)

structure Inputs (s : SvmState) (q : Slots) (b : Bundle) : Prop where
  payer : Address.Stored s (keyPtr q.g) b.g.raw.account.key
  cfg : Parent s q.cfg b.cfg
  dom : Parent s q.domain b.domain
  market : Parent s q.market b.market
  mint : Address.Stored s (keyPtr q.mint) b.mint.raw.account.key
  vault : Address.Stored s (keyPtr q.vault) b.vault.raw.account.key

theorem Inputs.later {n : Nat} (a : Inputs s q b) (fr : GovernInput.Frame s t n) : Inputs t q b :=
  ⟨GovernInput.keyAfter a.payer fr,a.cfg.later fr,a.dom.later fr,a.market.later fr,
    GovernInput.keyAfter a.mint fr,GovernInput.keyAfter a.vault fr⟩

variable (lay : Layout q b) (im : Images s q rt b) (paid : Paid s v i f t q rt b)
include lay im paid

omit lay in
theorem stack : t.stackSp.toNat ≤ ACC_MEM_LO.toNat := by
  obtain ⟨u,a,token⟩ := paid.vault
  exact Nat.le_trans paid.pool.2.stack (Nat.le_trans paid.fees.2.stack (Nat.le_trans paid.ins.2.stack
    (Nat.le_trans token.keep.stack (Nat.le_trans a.2.stack im.low))))

theorem before : Window s t ((q.g+ABI.accLamportsOffset).toNat+8) (ownerPtr q.vault).toNat := by
  obtain ⟨u,a,token⟩ := paid.vault
  have low := im.low
  have gl := lay.low
  have coin := lay.coin
  have gv := lay.gv
  have vo := lay.vault.owner
  have vk := lay.vault.key
  have vi := lay.vi
  have io := lay.ins.owner
  have fi := lay.ifee
  have fo := lay.fees.owner
  have fp := lay.fp
  have po := lay.pool.owner
  have h0 := a.2.stack
  have h1 := token.keep.stack
  have h2 := paid.ins.2.stack
  have h3 := paid.fees.2.stack
  let lo := (q.g+ABI.accLamportsOffset).toNat+8
  let hi := (ownerPtr q.vault).toNat
  have w : Window s t lo hi := by
    unfold lo hi
    exact (Window.call a.2 (by omega) (Nat.le_refl _) (Nat.le_refl _)).join
      ((Window.call token.keep (by omega) (Nat.le_refl _) (Nat.le_refl _)).join
       ((Window.call (d:=q.ins) paid.ins.2 (by omega) (Nat.le_refl _) (by omega)).join
        ((Window.call (d:=q.fees) paid.fees.2 (by omega) (Nat.le_refl _) (by omega)).join
         (Window.call (d:=q.pool) paid.pool.2 (by omega) (Nat.le_refl _) (by omega)))))
  exact w

theorem inputs : Inputs t q b := by
  have w := before lay im paid
  have gl := lay.low
  have coin := lay.coin
  have gv := lay.gv
  have vo := lay.vault.owner
  have vk := lay.vault.key
  have endLow := stack im paid
  have parent (d : Ptr) (r : Row) (row : BankSlot.Slot s d r.raw r.funds)
      (bounds : Between q.g d q.vault r) : Parent t d r := by
    obtain ⟨l,m,r⟩ := bounds
    exact ⟨⟨by omega,w.bytesAt row.info.address.bytes l
      (by rw [width];omega)⟩,w.bytesAt row.data (by omega) r,by omega⟩
  exact ⟨paid.pool.1.signer,parent _ _ im.cfg lay.cfg,parent _ _ im.domain lay.dom,
    parent _ _ im.market lay.market,(parent _ _ im.mint lay.mint).key,
    ⟨by omega,w.bytesAt im.vault.info.address.bytes (by omega)
      (by rw [width];omega)⟩⟩

theorem allocations : Allocations t q rt b := by
  obtain ⟨u,a,token⟩ := paid.vault
  have low := im.low
  have gl := lay.low
  have coin := lay.coin
  have gv := lay.gv
  have vi := lay.vi
  have io := lay.ins.owner
  have fi := lay.ifee
  have fo := lay.fees.owner
  have fp := lay.fp
  have po := lay.pool.owner
  have h0 := a.2.stack
  have h1 := token.keep.stack
  have h2 := paid.ins.2.stack
  have h3 := paid.fees.2.stack
  have width : (vault b).length = 165 := by
    simp only [vault,CreateDomainHost.physical,Creation.zeros,List.length_append,
      List.length_replicate,asBytes,width,List.length_cons,List.length_nil]
  have vaultRow : Record v q.vault CreateDomainToken.classic 165 (credit rt b.vault 165) (vault b) :=
    ⟨token.balance.trans a.1.credit,token.program.bytes,token.width,token.bytes,width⟩
  have wv : Window v i (q.vault.toNat+40) (ownerPtr q.ins).toNat :=
    Window.call (d:=q.ins) paid.ins.2 (by omega) (by omega) (by omega)
  have wi : Window i f (q.vault.toNat+40) (ownerPtr q.fees).toNat :=
    Window.call (d:=q.fees) paid.fees.2 (by omega) (by omega) (by omega)
  have wf : Window f t (q.vault.toNat+40) (ownerPtr q.pool).toNat :=
    Window.call (d:=q.pool) paid.pool.2 (by omega) (by omega) (by omega)
  have insRow : Record i q.ins rt.env.program 92 (credit rt b.ins 92) (Creation.zeros 92) :=
    Record.allocated paid.ins.1
  have feeRow : Record f q.fees rt.env.program 69 (credit rt b.fees 69) (Creation.zeros 69) :=
    Record.allocated paid.fees.1
  have x := vaultRow.shift lay.vault wv (by omega) (by omega) (Nat.le_of_lt (UInt64.toNat_lt _))
  have y := x.shift lay.vault wi (by omega) (by omega) (Nat.le_of_lt (UInt64.toNat_lt _))
  have z := insRow.shift lay.ins wi (by omega) (by omega) (Nat.le_of_lt (UInt64.toNat_lt _))
  exact ⟨y.shift lay.vault wf (by omega) (by omega) (Nat.le_of_lt (UInt64.toNat_lt _)),
    z.shift lay.ins wf (by omega) (by omega) (Nat.le_of_lt (UInt64.toNat_lt _)),
    feeRow.shift lay.fees wf (by omega) (by omega) (Nat.le_of_lt (UInt64.toNat_lt _)),
    Record.allocated paid.pool.1⟩

end Program.MarketReservesAccount
