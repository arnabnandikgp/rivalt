import BackstopRegisterPost
import MarketReservesFrame

namespace Program.BackstopRegisterSpace
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open BackstopRegisterRule
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {f : Fixed} {k : Bumps}
open BackstopRegisterWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open MarketReservesSpace (Zone)
open BackstopRegisterInput (Original slot)
open BankTable (member)
open StartInput (Input)

structure Layout (q : Slots) (f : Fixed) : Prop where
  first : ACC_MEM_LO.toNat ≤ (keyPtr q.g).toNat
  gov : (keyPtr q.g).toNat+32 ≤ (keyPtr q.o).toNat
  payer : (keyPtr q.o).toNat+32 ≤ (q.o+ABI.accLamportsOffset).toNat
  head : (q.o+ABI.accLamportsOffset).toNat+8 ≤ (keyPtr q.c).toNat
  cfg : (keyPtr q.c).toNat+32 ≤ (dataPtr q.c).toNat
  cd : (dataPtr q.c).toNat+f.cfg.raw.data.length ≤ (keyPtr q.d).toNat
  dom : (keyPtr q.d).toNat+32 ≤ (dataPtr q.d).toNat
  dm : (dataPtr q.d).toNat+f.dom.raw.data.length ≤ (keyPtr q.m).toNat
  market : (keyPtr q.m).toNat+32 ≤ (dataPtr q.m).toNat
  mb : (dataPtr q.m).toNat+f.m.raw.data.length ≤ (keyPtr q.b).toNat
  budget : (keyPtr q.b).toNat+32 ≤ (dataPtr q.b).toNat
  bs : (dataPtr q.b).toNat+f.b.raw.data.length ≤ (keyPtr q.src).toNat
  src : (keyPtr q.src).toNat+32 ≤ (dataPtr q.src).toNat
  sr : (dataPtr q.src).toNat+f.src.raw.data.length ≤ q.root.toNat
  root : Zone q.root
  pos : Zone q.pos
  cap : Zone q.cap
  rp : q.root.toNat+88+10240 ≤ q.pos.toNat
  pc : q.pos.toNat+88+10240 ≤ q.cap.toNat
  endAt : q.cap.toNat+88+10240 ≤ q.ix.toNat

theorem layout (h : Input s p len xs rt (f.list rest)) (orig : Original xs) :
    Layout (slots p len xs) f := by
  have many := BackstopRegisterInput.many h
  have full (i : Nat) (lt : i < 11) := BankFundSpace.slot h.bank (i:=i) (by omega) (orig i lt)
  have zone (i : Nat) (lt : i < 11) : Zone (accPtr p xs i) := by
    have z := full i lt
    have endAt := z.pad
    have top := (accPtr p xs (i+1)).toNat_lt
    exact ⟨z.low,z.key,z.owner,z.funds,u64_add_ofNat_toNat_noWrap (k:=80) (by omega),z.data,by omega⟩
  have bound (i : Nat) (r : Row) (lt : i < 11) (eq : (f.list rest)[i]? = some r) :
      (dataPtr (accPtr p xs i)).toNat+r.raw.data.length ≤ (accPtr p xs (i+1)).toNat := by
    rw [(slot h orig lt eq).2]
    exact (BankSpan.bounds h.bank.wire (member (i:=i) (by omega)) (orig i lt)).limit
  have next (i : Nat) (lt : i < 11) : (accPtr p xs i).toNat ≤ (keyPtr (accPtr p xs i)).toNat :=
    by rw [(full i lt).key];omega
  have mid (i : Nat) (lt : i < 11) :
      (keyPtr (accPtr p xs i)).toNat+32 ≤ (dataPtr (accPtr p xs i)).toNat :=
    by rw [(full i lt).key,(full i lt).data];omega
  have g := full 0 (by decide)
  have o := full 1 (by decide)
  have c := full 2 (by decide)
  have go : (accPtr p xs 0).toNat+88+10240 ≤ (accPtr p xs 1).toNat := g.pad
  have oc : (accPtr p xs 1).toNat+88+10240 ≤ (accPtr p xs 2).toNat := o.pad
  refine ⟨Nat.le_trans g.low (next 0 (by decide)),?_,?_,?_,mid 2 (by decide),
    Nat.le_trans (bound 2 _ (by decide) rfl) (next 3 (by decide)),mid 3 (by decide),
    Nat.le_trans (bound 3 _ (by decide) rfl) (next 4 (by decide)),mid 4 (by decide),
    Nat.le_trans (bound 4 _ (by decide) rfl) (next 5 (by decide)),mid 5 (by decide),
    Nat.le_trans (bound 5 _ (by decide) rfl) (next 6 (by decide)),mid 6 (by decide),
    bound 6 _ (by decide) rfl,zone 7 (by decide),zone 8 (by decide),zone 9 (by decide),
    (full 7 (by decide)).pad,(full 8 (by decide)).pad,
    Nat.le_trans (full 9 (by decide)).pad (BankFundSpace.after h.bank (i:=9) (by omega))⟩
  · simp only [slots,g.key,o.key];omega
  · simp only [slots,o.key,o.funds];omega
  · simp only [slots,o.funds,c.key];omega

end Program.BackstopRegisterSpace
