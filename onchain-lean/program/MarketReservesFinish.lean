import MarketReservesAuthority
import MarketReservesWrite

namespace Program.MarketReservesFinish
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open MarketReservesRule (Bundle Bumps)
open MarketReservesWire (Slots slots)
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (asBytes)
variable {s t u v w : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {b : Bundle}
    {rt : StartRule.Runtime} {rest : List Row} {q : Slots} {k : Bumps}
open MarketReservesRule (insurance fees settlement header mid)
open MarketReservesSpace (Layout)
open MarketReservesAccount (Inputs Allocations)
open MarketReservesFrame (Window)
open FundChunk (Chunk)
variable {n : Ptr}

def write (q : Slots) (k : Bumps) : SolanaM Unit := do
  MarketReserves.insurance q.ins q.market q.vault k.ins k.vault k.auth
  MarketReserves.feesWrite q.fees q.market k.fees
  MarketReserves.settlement q.pool q.domain q.market k.pool

def finish (q : Slots) (n : Ptr) (k : Bumps) : SolanaM Unit := do
  if n == 12 then write q k
  else
    SolanaM.require (n <= 255) 6000
    MarketReserves.extra q.sys (n-12).toUInt8.toUInt64

theorem gate : finish q n k s = .ok () t ↔ n = 12 ∧ write q k s = .ok () t := by
  rw [finish]
  by_cases h : n = 12
  · rw [ite_eq_left (beq_iff_eq.mpr h),and_iff_right h]
  · simp only [beq_iff_eq,h,ite_false,false_and,bind_ok_iff]
    rw [iff_false]
    rintro ⟨_,_,_,last⟩
    exact MarketReservesWire.scan _ _ _ _ last

structure Saved (s t : SvmState) (q : Slots) (b : Bundle) (k : Bumps) : Prop where
  writes : ∃ u v, Chunk s u (dataPtr q.ins) 92 (insurance b k) ∧
    Chunk u v (dataPtr q.fees) 69 (fees b k) ∧ Chunk v t (dataPtr q.pool) 88 (settlement b k)

theorem later (a : Allocations s q rt b) (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat)
    (lay : Layout q b) (fr : GovernInput.Frame s t 408) :
    Allocations t q rt b := by
  have w := Window.stack (hi:=2^64) fr low
  exact ⟨a.vault.shift lay.vault w (by have := lay.vault.low;omega)
      (by have := lay.vault.pad;omega) (Nat.le_refl _),
    a.ins.shift lay.ins w (by have := lay.ins.low;omega)
      (by have := lay.ins.pad;omega) (Nat.le_refl _),
    a.fees.shift lay.fees w (by have := lay.fees.low;omega)
      (by have := lay.fees.pad;omega) (Nat.le_refl _),
    a.pool.shift lay.pool w (by have := lay.pool.low;omega)
      (by have := lay.pool.pad;omega) (Nat.le_refl _)⟩

theorem written (head : header rt b) (lay : Layout q b) (im : Inputs s q b)
    (a : Allocations s q rt b) (k : Bumps) :
    ∃ t, write q k s = .ok () t ∧ Saved s t q b k := by
  have widthM := head.2.2.2.2.1.2.2.1
  have four : (mid b).length = 4 := by
    simp only [mid,Governance.field,List.length_take,List.length_drop]
    omega
  have top := im.market.bytes.fits
  have id : BytesAt s (dataPtr q.market+42) (mid b) := FundChunk.part im.market.bytes 42 4 (by omega)
  have off : (dataPtr q.market+42).toNat = (dataPtr q.market).toNat+42 :=
    u64_add_ofNat_toNat_noWrap (k:=42) (by omega)
  obtain ⟨_,km,m⟩ := lay.market
  obtain ⟨_,kd,d⟩ := lay.dom
  have vo := lay.vault.owner
  have vk := lay.vault.key
  have vi := lay.vi
  have io := lay.ins.data
  have fi := lay.ifee
  have fo := lay.fees.data
  have fp := lay.fp
  have po := lay.pool.data
  obtain ⟨u,op1,c1⟩ := MarketReservesWrite.ins b k im.market.key.bytes im.vault.bytes
    (by omega) (by omega) a.ins.payload
  obtain ⟨v,op2,c2⟩ := MarketReservesWrite.fee b k
    (c1.keep im.market.key.bytes (.inr (by rw [asBytes,width];omega))) (by omega)
    (c1.keep a.fees.payload (.inl (by omega)))
  have w : Window s v 0 (dataPtr q.ins).toNat :=
    (Window.chunk c1 (.inl (by omega))).join (Window.chunk c2 (.inl (by omega)))
  obtain ⟨t,op3,c3⟩ := MarketReservesWrite.pool b k
    (w.bytesAt im.dom.key.bytes (Nat.zero_le _) (by rw [asBytes,width];omega))
    (w.bytesAt id (Nat.zero_le _) (by omega)) four (by omega) (by omega)
    (c2.keep (c1.keep a.pool.payload (.inl (by omega))) (.inl (by omega)))
  exact ⟨t,by rw [write,CollectSequence.bind op1,CollectSequence.bind op2];exact op3,
    ⟨u,v,c1,c2,c3⟩⟩

end Program.MarketReservesFinish
