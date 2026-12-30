import StartInput

namespace Program.StartSpace
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open StartRule (distinct)
open AccountView (keyPtr dataPtr ownerPtr)
open BankTable (member)
open StartInput (Input many)
variable {s : SvmState} {x m y p ix : Ptr} {a b d sys : Row} {rt : StartRule.Runtime} {k : Key}
    {len : Ptr} {xs : List SerializedAccSpec} {rest : List Row}

/-- Only the first four slots must be original. Any suffix can still
contain compact repeats. -/
structure Layout (x m y ix : Ptr) (b : Row) : Prop where
  low : ACC_MEM_LO.toNat ≤ x.toNat
  coin : (x+ABI.accLamportsOffset).toNat = x.toNat+72
  left : x.toNat+88 ≤ m.toNat
  key : (keyPtr m).toNat = m.toNat+8
  data : (dataPtr m).toNat = m.toNat+88
  right : (dataPtr m).toNat+b.raw.data.length ≤ y.toNat
  owner : (ownerPtr y).toNat = y.toNat+40
  funds : (y+ABI.accLamportsOffset).toNat = y.toNat+72
  size : (y+ABI.accDataLenOffset).toNat = y.toNat+80
  target : (dataPtr y).toNat = y.toNat+88
  last : (dataPtr y).toNat+10240 ≤ ix.toNat

theorem layout (q : Input s p len xs rt (a::b::d::sys::rest)) (diff : distinct a b d sys) :
    Layout (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2) (OwnerPair.message p xs) b := by
  have sz := many q
  obtain ⟨p0,p1,p2,_⟩ := (StartInput.separate q).mpr diff
  have wire := q.bank.wire
  have first := BankFundSpace.slot q.bank (by omega) p0
  have mid := BankSpan.bounds wire (member (by omega)) p1
  have dst := BankFundSpace.slot q.bank (by omega) p2
  have sep := first.pad
  rw [Nat.zero_add] at sep
  have fit := dst.pad
  have limit := (accPtr p xs (2+1)).toNat_lt
  exact ⟨first.low,first.funds,by omega,mid.key,mid.data,
    by rw [(StartInput.slot q (r := b) (by omega) p1 rfl).2];exact mid.limit,
    dst.owner,dst.funds,u64_add_ofNat_toNat_noWrap (k := 80) (by omega),dst.data,
    by rw [dst.data];exact Nat.le_trans fit (BankFundSpace.after q.bank (by omega))⟩

end Program.StartSpace
