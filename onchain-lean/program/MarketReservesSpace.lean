import MarketReservesSerialize
import JournalOpenSpace

namespace Program.MarketReservesSpace
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open MarketReservesRule (Bundle Bumps)
open MarketReservesWire (Slots slots)
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (asBytes)
variable {s t u v w : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {b : Bundle}
    {rt : StartRule.Runtime} {rest : List Row} {q : Slots} {k : Bumps}
open MarketReservesInput
open JournalOpenSpace (Between)
open BankTable (member)
open StartInput (Input)

structure Zone (d : Ptr) : Prop where
  low : ACC_MEM_LO.toNat ≤ d.toNat
  key : (keyPtr d).toNat = d.toNat+8
  owner : (ownerPtr d).toNat = d.toNat+40
  cash : (d+ABI.accLamportsOffset).toNat = d.toNat+72
  size : (d+ABI.accDataLenOffset).toNat = d.toNat+80
  data : (dataPtr d).toNat = d.toNat+88
  pad : d.toNat+88+10240 ≤ 2^64

structure Layout (q : Slots) (b : Bundle) : Prop where
  low : ACC_MEM_LO.toNat ≤ q.g.toNat
  coin : (q.g+ABI.accLamportsOffset).toNat = q.g.toNat+72
  cfg : Between q.g q.cfg q.vault b.cfg
  dom : Between q.g q.domain q.vault b.domain
  market : Between q.g q.market q.vault b.market
  mint : Between q.g q.mint q.vault b.mint
  vault : Zone q.vault
  ins : Zone q.ins
  fees : Zone q.fees
  pool : Zone q.pool
  gv : q.g.toNat+88+10240 ≤ q.vault.toNat
  vi : q.vault.toNat+88+10240 ≤ q.ins.toNat
  ifee : q.ins.toNat+88+10240 ≤ q.fees.toNat
  fp : q.fees.toNat+88+10240 ≤ q.pool.toNat

theorem layout (h : Input s p len xs rt (bundleRows b rest))
    (orig : Originals xs) : Layout (slots p xs len) b := by
  have many := many h
  have full (i : Nat) (lt : i < 12) (ne : i ≠ 5) :=
    BankFundSpace.slot h.bank (i:=i) (by omega) (orig i lt ne)
  have first := full 0 (by decide) (by decide)
  have dst := full 6 (by decide) (by decide)
  have apart (i : Nat) (r : Row) (lo : 1 ≤ i) (hi : i < 5)
      (eq : (bundleRows b rest)[i]? = some r) :
      Between (accPtr p xs 0) (accPtr p xs i) (accPtr p xs 6) r := by
    have mb := BankSpan.bounds h.bank.wire (member (i:=i) (by omega)) (orig i (by omega) (by omega))
    have left := BankFundSpace.monotone h.bank lo (by omega)
    have right := BankFundSpace.monotone h.bank (i:=i+1) (j:=6) (by omega) (by omega)
    have width := (slot h (i:=i) (by omega) (orig i (by omega) (by omega)) eq).2
    have pad : (accPtr p xs 0).toNat+88+10240 ≤ (accPtr p xs 1).toNat := first.pad
    have coin := first.funds
    have key := mb.key
    have owner := dst.owner
    have limit := mb.limit
    exact ⟨by omega,(BankSpan.before mb).1,by omega⟩
  have zone (i : Nat) (lo : 6 ≤ i) (hi : i < 10) : Zone (accPtr p xs i) := by
    have z := full i (by omega) (by omega)
    have endAt := z.pad
    have top := (accPtr p xs (i+1)).toNat_lt
    exact ⟨z.low,z.key,z.owner,z.funds,u64_add_ofNat_toNat_noWrap (k:=80) (by omega),z.data,by omega⟩
  exact ⟨first.low,first.funds,apart 1 _ (by decide) (by decide) rfl,
    apart 2 _ (by decide) (by decide) rfl,apart 3 _ (by decide) (by decide) rfl,
    apart 4 _ (by decide) (by decide) rfl,zone 6 (by decide) (by decide),
    zone 7 (by decide) (by decide),zone 8 (by decide) (by decide),zone 9 (by decide) (by decide),
    BankFundSpace.prior h.bank (i:=0) (j:=6) (by decide) (by omega) (orig 0 (by decide) (by decide)),
    dst.pad,(full 7 (by decide) (by decide)).pad,(full 8 (by decide) (by decide)).pad⟩

end Program.MarketReservesSpace
