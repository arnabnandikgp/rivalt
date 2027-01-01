import JournalOpenPayment

namespace Program.JournalOpenSpace
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open AccountView (dataPtr keyPtr ownerPtr)
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {env : Governance.Env} {msg : Bytes} {bump : UInt8} {rows rest out : List Row}
open JournalOpenRule
variable {f : Fixed}
open JournalOpenHeader (Slots slots Images)
open BankTable (member)
open StartInput (Input)
variable {q : Slots}
open GovernInput (Frame keyAfter below)
open BankSetupMap (Call)

/-- Each parent lies entirely between the lamport debit and the new
journal. Data beyond the fixed Borsh prefix remains part of the frame. -/
structure Between (g a y : Ptr) (r : Row) : Prop where
  left : (g+ABI.accLamportsOffset).toNat+8 ≤ (keyPtr a).toNat
  mid : (keyPtr a).toNat+32 ≤ (dataPtr a).toNat
  right : (dataPtr a).toNat+r.raw.data.length ≤ (ownerPtr y).toNat

structure Layout (q : Slots) (f : Fixed) : Prop where
  low : ACC_MEM_LO.toNat ≤ q.g.toNat
  coin : (q.g+ABI.accLamportsOffset).toNat = q.g.toNat+72
  cfg : Between q.g q.c q.y f.cfg
  dom : Between q.g q.d q.y f.dom
  market : Between q.g q.m q.y f.market
  insurance : Between q.g q.i q.y f.insurance
  owner : (ownerPtr q.y).toNat = q.y.toNat+40
  balance : (q.y+ABI.accLamportsOffset).toNat = q.y.toNat+72
  size : (q.y+ABI.accDataLenOffset).toNat = q.y.toNat+80
  target : (dataPtr q.y).toNat = q.y.toNat+88
  last : (dataPtr q.y).toNat+10240 ≤ q.ix.toNat

theorem layout (h : Input s p len xs rt (f.list rest)) (diff : distinct f = true) :
    Layout (slots p len xs) f := by
  have many := JournalOpenInput.many h
  have orig := (JournalOpenInput.unique h).mpr diff
  have slot (i : Nat) (lt : i < 7) :=
    BankFundSpace.slot h.bank (i:=i) (by omega) (orig i lt)
  have first := slot 0 (by decide)
  have dst := slot 5 (by decide)
  have apart (i : Nat) (r : Row) (lo : 1 ≤ i) (hi : i < 5)
      (eq : (f.list rest)[i]? = some r) :
      Between (accPtr p xs 0) (accPtr p xs i) (accPtr p xs 5) r := by
    have mb := BankSpan.bounds h.bank.wire (member (i:=i) (by omega)) (orig i (by omega))
    have left := BankFundSpace.monotone h.bank lo (by omega)
    have right := BankFundSpace.monotone h.bank (i:=i+1) (j:=5) hi (by omega)
    have width := (JournalOpenInput.slot h orig (by omega) eq).2
    have pad : (accPtr p xs 0).toNat+88+10240 ≤ (accPtr p xs 1).toNat := first.pad
    have coin := first.funds
    have key := mb.key
    have owner := dst.owner
    have limit := mb.limit
    exact ⟨by omega,(BankSpan.before mb).1,by omega⟩
  have bound := dst.pad
  have limit := (accPtr p xs (5+1)).toNat_lt
  exact ⟨first.low,first.funds,apart 1 _ (by decide) (by decide) rfl,
    apart 2 _ (by decide) (by decide) rfl,apart 3 _ (by decide) (by decide) rfl,
    apart 4 _ (by decide) (by decide) rfl,dst.owner,dst.funds,
    u64_add_ofNat_toNat_noWrap (k:=80) (by change (accPtr p xs 5).toNat+80 < 2^64;omega),dst.data,
    by change (dataPtr (accPtr p xs 5)).toNat+10240 ≤ _
       rw [dst.data];exact Nat.le_trans bound (BankFundSpace.after h.bank (i:=5) (by omega))⟩

structure Parent (s : SvmState) (p : Ptr) (r : Row) : Prop where
  key : Address.Stored s (keyPtr p) r.raw.account.key
  bytes : BytesAt s (dataPtr p) r.raw.data
  above : s.stackSp.toNat ≤ (dataPtr p).toNat

variable {r : Row} {used : Nat}

theorem Parent.later (im : Parent s p r) (fr : Frame s t used) : Parent t p r :=
  ⟨keyAfter im.key fr,OwnerScratch.keepInput im.bytes im.above (below fr),
    Nat.le_trans (by have := fr.level;omega) im.above⟩

theorem parent (im : MakerHeader.Image s p r.raw)
    (apart : Between q.g p q.y r) (call : Call s t q.g q.y 204) :
    Parent t p r := by
  obtain ⟨left,mid,right⟩ := apart
  have key := im.info.address
  refine ⟨⟨Nat.le_trans call.stack key.above,BankSetupMap.read call key.bytes key.above left ?_⟩,
    BankSetupMap.read call im.bytes im.above (by omega) right,Nat.le_trans call.stack im.above⟩
  rw [width]
  omega

end Program.JournalOpenSpace
