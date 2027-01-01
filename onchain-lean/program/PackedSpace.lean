import PackedInput

namespace Program.PackedSpace
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open PackedPlan (distinct)
open AccountView (keyPtr dataPtr ownerPtr)
open GovernInput (Frame)
open BankTable (member)
open BankSetupMap (Call)
open StartInput (Input slot)
open PackedInput (many separate)
variable {s t u : SvmState} {x m pos y z p ix : Ptr} {a b c d sys : Row} {k : Key}
    {rt : StartRule.Runtime} {tail : List Row} {xs : List SerializedAccSpec} {len : Ptr} {r : Ptr}
    {i j used : Nat} {rest : List Row}

structure Layout (x m pos y z ix : Ptr) (b c : Row) : Prop where
  base : StartSpace.Layout x m y ix b
  payer : (keyPtr x).toNat = x.toNat+8
  mid : (dataPtr m).toNat+b.raw.data.length ≤ pos.toNat
  key : (keyPtr pos).toNat = pos.toNat+8
  data : (dataPtr pos).toNat = pos.toNat+88
  last : (dataPtr pos).toNat+c.raw.data.length ≤ y.toNat
  endAt : (dataPtr y).toNat+10240 ≤ z.toNat
  next : z.toNat ≤ ix.toNat

theorem layout (q : Input s p len xs rt (a::b::c::d::sys::rest))
    (diff : distinct a b c d sys) :
    Layout (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2) (accPtr p xs 3)
      (accPtr p xs 4) (OwnerPair.message p xs) b c := by
  have sz := many q
  obtain ⟨⟨p0,p1,p2,p3⟩,_⟩ := (separate q).mpr diff
  have wire := q.bank.wire
  have first := BankFundSpace.slot q.bank (by omega) p0
  have ma := BankSpan.bounds wire (member (by omega)) p1
  have ip := BankSpan.bounds wire (member (by omega)) p2
  have dst := BankFundSpace.slot q.bank (by omega) p3
  have sep := first.pad
  have fit := dst.pad
  rw [Nat.zero_add] at sep
  rw [show 3+1 = 4 by rfl] at fit
  have limit := (accPtr p xs 4).toNat_lt
  have mid : (dataPtr (accPtr p xs 1)).toNat+b.raw.data.length ≤ (accPtr p xs 2).toNat := by
    rw [(slot q (r := b) (by omega) p1 rfl).2];exact ma.limit
  have last : (dataPtr (accPtr p xs 2)).toNat+c.raw.data.length ≤ (accPtr p xs 3).toNat := by
    rw [(slot q (r := c) (by omega) p2 rfl).2];exact ip.limit
  have lo := ip.data
  have endAt : (dataPtr (accPtr p xs 3)).toNat+10240 ≤ (accPtr p xs 4).toNat := by
    rw [dst.data];exact fit
  have next := BankFundSpace.after q.bank (i := 3) (by omega)
  exact ⟨⟨first.low,first.funds,by omega,ma.key,ma.data,by omega,dst.owner,dst.funds,
    u64_add_ofNat_toNat_noWrap (k := 80) (by omega),dst.data,Nat.le_trans endAt next⟩,
    first.key,mid,ip.key,ip.data,last,endAt,next⟩

/-- All bytes starting at the System account survive allocation and
the subsequent authority checks. This includes a compact tail marker. -/
structure Suffix (s t : SvmState) (z : Ptr) : Prop where
  level : t.stackSp.toNat ≤ s.stackSp.toNat
  same : ∀ j : Ptr, z.toNat ≤ j.toNat → t.mem j = s.mem j

theorem suffix (q : Layout x m pos y z ix b c) (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat)
    (call : Call s u x y 6349) (f : Frame u t used) : Suffix s t z := by
  have stack := call.stack
  have level := f.level
  have edge := q.endAt
  obtain ⟨floor,coin,left,_,data,right,owner,_,_,target,_⟩ := q.base
  refine ⟨by omega,?_⟩
  intro j ge
  rw [f.keep _ (by omega)]
  apply call.keep _ (by omega)
  change _ ∧ ¬ inSpanNat (ownerPtr y) (48+6349) j
  unfold inSpanNat
  constructor <;> omega

end Program.PackedSpace
