import CohortCloseView

namespace Program.CohortCloseSpace
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open CohortCloseRule
open CohortCloseWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows tail post out : List Row} {b : Bundle} {q : Slots}

open CohortCloseInput (count separate slot)
open CohortCloseCreateRule (Layout)
open MarketReservesSpace (Zone)
open JournalOpenSpace (Between)
open BankTable (member)
open StartInput (Input)

structure Space (q : Slots) (b : Bundle) : Prop where
  low : ACC_MEM_LO.toNat ≤ q.payer.toNat
  posts : Layout q.posts
  endAt : q.g.toNat + 88 + 10240 ≤ q.ix.toNat
  next : q.g.toNat + 88 + 10240 ≤ q.first.toNat
  d : Between q.payer q.d q.r b.d
  m : Between q.payer q.m q.r b.m
  i : Between q.payer q.i q.r b.i
  mint : Between q.payer q.mint q.r b.mint
  a : Between q.payer q.a q.r b.a
  v : Between q.payer q.v q.r b.v
  l : Between q.payer q.l q.r b.l
  x : Between q.payer q.x q.r b.x
  w : Between q.payer q.w q.r b.w
  pool : Between q.payer q.pool q.r b.pool
  j : Between q.payer q.j q.r b.j
  tok : Between q.payer q.tok q.r b.tok
  st : Between q.payer q.st q.r b.st
  risk : Between q.payer q.risk q.r b.risk
  ly : Between q.payer q.ly q.r b.ly
  ma : Between q.payer q.ma q.r b.ma
  ip : Between q.payer q.ip q.r b.ip
  ex : Between q.payer q.ex q.r b.ex
  c : Between q.payer q.c q.r b.c

theorem bounds (h : Input s p len xs rt (b.list tail))
    (diff : distinct (b.list []) = true) : Space (slots p len xs) b := by
  have many := count h
  have orig := (separate h).mp diff
  have full (i : Nat) (lt : i < 23) :=
    BankFundSpace.slot h.bank (i:=i) (by omega) (orig i lt)
  have first := full 0 (by decide)
  have dst := full 20 (by decide)
  have last := full 21 (by decide)
  have apart (i : Nat) (r : Row) (lo : 1 ≤ i) (hi : i < 20)
      (eq : (b.list tail)[i]? = some r) :
      Between (accPtr p xs 0) (accPtr p xs i) (accPtr p xs 20) r := by
    have mb := BankSpan.bounds h.bank.wire (member (i:=i) (by omega)) (orig i (by omega))
    have left := BankFundSpace.monotone h.bank lo (by omega)
    have right := BankFundSpace.monotone h.bank (i:=i+1) (j:=20) (by omega) (by omega)
    have width := (slot h (i:=i) (by omega) (orig i (by omega)) eq).2
    have pad : (accPtr p xs 0).toNat+88+10240 ≤ (accPtr p xs 1).toNat := first.pad
    have coin := first.funds
    have key := mb.key
    have owner := dst.owner
    have limit := mb.limit
    exact ⟨by omega,(BankSpan.before mb).1,by omega⟩
  have zone (i : Nat) (hi : i < 23) : Zone (accPtr p xs i) := by
    have z := full i hi
    have endAt := z.pad
    have top := (accPtr p xs (i+1)).toNat_lt
    exact ⟨z.low,z.key,z.owner,z.funds,u64_add_ofNat_toNat_noWrap (k:=80) (by omega),z.data,by omega⟩
  have lay : Layout (slots p len xs).posts :=
    ⟨first.funds,zone 20 (by decide),zone 21 (by decide),
      BankFundSpace.prior h.bank (i:=0) (j:=20) (by decide) (by omega) (orig 0 (by decide)),dst.pad⟩
  exact ⟨first.low,lay,Nat.le_trans last.pad (BankFundSpace.after h.bank (i:=21) (by omega)),
    Nat.le_trans last.pad (BankFundSpace.monotone h.bank (i:=22) (j:=23) (by decide) (by omega)),
    apart 1 b.d (by decide) (by decide) rfl,
    apart 2 b.m (by decide) (by decide) rfl,
    apart 3 b.i (by decide) (by decide) rfl,
    apart 4 b.mint (by decide) (by decide) rfl,
    apart 5 b.a (by decide) (by decide) rfl,
    apart 6 b.v (by decide) (by decide) rfl,
    apart 7 b.l (by decide) (by decide) rfl,
    apart 8 b.x (by decide) (by decide) rfl,
    apart 9 b.w (by decide) (by decide) rfl,
    apart 10 b.pool (by decide) (by decide) rfl,
    apart 11 b.j (by decide) (by decide) rfl,
    apart 12 b.tok (by decide) (by decide) rfl,
    apart 13 b.st (by decide) (by decide) rfl,
    apart 14 b.risk (by decide) (by decide) rfl,
    apart 15 b.ly (by decide) (by decide) rfl,
    apart 16 b.ma (by decide) (by decide) rfl,
    apart 17 b.ip (by decide) (by decide) rfl,
    apart 18 b.ex (by decide) (by decide) rfl,
    apart 19 b.c (by decide) (by decide) rfl⟩

end Program.CohortCloseSpace
