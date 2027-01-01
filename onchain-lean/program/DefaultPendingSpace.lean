import DefaultPendingFields
import DefaultPendingCheck
import DefaultPendingAllocation

namespace Program.DefaultPendingSpace
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open DefaultPendingRule
open DefaultPendingWire (Slots headers slots)
open BankSlot (Slot)
variable {s t u v : SvmState} {q : Slots} {b : Bundle} {rt : Runtime}
    {p len : Ptr} {xs : List SerializedAccSpec} {msg : Bytes} {rest : List Row}
open JournalOpenSpace (Between Parent)
open BankSetupMap (Call Outside)
open DefaultPendingHeader (Images)
open StartInput (Input)
open BankTable (member)

structure Layout (q : Slots) (b : Bundle) : Prop where
  payer : (keyPtr q.g).toNat = q.g.toNat+8
  coin : (q.g+ABI.accLamportsOffset).toNat = q.g.toNat+72
  d : Between q.g q.d q.dst b.d
  m : Between q.g q.m q.dst b.m
  st : Between q.g q.st q.dst b.st
  risk : Between q.g q.risk q.dst b.risk
  ma : Between q.g q.ma q.dst b.ma
  ip : Between q.g q.ip q.dst b.ip
  l : Between q.g q.l q.dst b.l
  r : Between q.g q.r q.dst b.r
  riskBeforeKey : (dataPtr q.risk).toNat + b.risk.raw.data.length ≤ (keyPtr q.dst).toNat
  left : (q.g+ABI.accLamportsOffset).toNat+8 ≤ (keyPtr q.dst).toNat
  key : (keyPtr q.dst).toNat+32 ≤ (ownerPtr q.dst).toNat
  owner : (ownerPtr q.dst).toNat = q.dst.toNat+40
  balance : (q.dst+ABI.accLamportsOffset).toNat = q.dst.toNat+72
  size : (q.dst+ABI.accDataLenOffset).toNat = q.dst.toNat+80
  target : (dataPtr q.dst).toNat = q.dst.toNat+88
  last : (dataPtr q.dst).toNat+10240 ≤ q.ix.toNat
  page : (dataPtr q.dst).toNat+10240 ≤ q.first.toNat

theorem layout (h : Input s p len xs rt (rows b rest)) (diff : distinct b) :
    Layout (slots p xs len) b := by
  have many := DefaultPendingInput.many h
  have orig := DefaultPendingInput.splitSlots h ((DefaultPendingInput.canonical h).mpr diff)
  have slot (i : Nat) (lt : i < 11) :=
    BankFundSpace.slot h.bank (i:=i) (by omega) (orig i lt)
  have first := slot 0 (by decide)
  have dst := slot 9 (by decide)
  have apart (i : Nat) (r : Row) (lo : 1 ≤ i) (hi : i < 9)
      (eq : (rows b rest)[i]? = some r) :
      Between (accPtr p xs 0) (accPtr p xs i) (accPtr p xs 9) r ∧
      (dataPtr (accPtr p xs i)).toNat + r.raw.data.length ≤ (keyPtr (accPtr p xs 9)).toNat := by
    have mb := BankSpan.bounds h.bank.wire (member (i:=i) (by omega)) (orig i (by omega))
    have left := BankFundSpace.monotone h.bank lo (by omega)
    have right := BankFundSpace.monotone h.bank (i:=i+1) (j:=9) hi (by omega)
    have width : r.raw.data.length = (BankTable.descriptor xs i).dataLen.toNat := by
      rw [Option.some.inj (eq.symm.trans (h.original i (by omega) (orig i (by omega))))]
      exact BankTable.size
    have pad : (accPtr p xs 0).toNat+88+10240 ≤ (accPtr p xs 1).toNat := first.pad
    have coin := first.funds
    have key := mb.key
    have owner := dst.owner
    have limit := mb.limit
    have dstKey := dst.key
    exact ⟨⟨by omega,(BankSpan.before mb).1,by omega⟩,by omega⟩
  have bound := dst.pad
  have limit := (accPtr p xs (9+1)).toNat_lt
  have key := dst.key
  have owner := dst.owner
  have left := BankFundSpace.monotone h.bank (i:=1) (j:=9) (by decide) (by omega)
  have coin := first.funds
  have pad : (accPtr p xs 0).toNat+88+10240 ≤ (accPtr p xs 1).toNat := first.pad
  refine ⟨first.key,first.funds,
    (apart 1 b.d (by decide) (by decide) rfl).1,
    (apart 2 b.m (by decide) (by decide) rfl).1,
    (apart 3 b.st (by decide) (by decide) rfl).1,
    (apart 4 b.risk (by decide) (by decide) rfl).1,
    (apart 5 b.ma (by decide) (by decide) rfl).1,
    (apart 6 b.ip (by decide) (by decide) rfl).1,
    (apart 7 b.l (by decide) (by decide) rfl).1,
    (apart 8 b.r (by decide) (by decide) rfl).1,
    (apart 4 b.risk (by decide) (by decide) rfl).2,?_,?_,dst.owner,dst.funds,
    u64_add_ofNat_toNat_noWrap (k:=80) (by change (accPtr p xs 9).toNat+80 < 2^64;omega),
    dst.data,?_,?_⟩
  · change (accPtr p xs 0+ABI.accLamportsOffset).toNat+8 ≤ (keyPtr (accPtr p xs 9)).toNat
    omega
  · change (keyPtr (accPtr p xs 9)).toNat+32 ≤ (ownerPtr (accPtr p xs 9)).toNat
    omega
  · change (dataPtr (accPtr p xs 9)).toNat+10240 ≤ _
    rw [dst.data];exact Nat.le_trans bound (BankFundSpace.after h.bank (i:=9) (by omega))
  · change (dataPtr (accPtr p xs 9)).toNat+10240 ≤ _
    rw [dst.data];exact Nat.le_trans bound (BankFundSpace.monotone h.bank (j:=11) (by decide) many)

theorem parent {r : Row} (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat)
    (im : Slot s p r.raw r.funds) (apart : Between q.g p q.dst r)
    (call : Call s t q.g q.dst 198) : Parent t p r := by
  obtain ⟨left,mid,right⟩ := apart
  have key := im.info.address
  have above := Nat.le_trans low im.high
  refine ⟨⟨Nat.le_trans call.stack key.above,BankSetupMap.read call key.bytes key.above left ?_⟩,
    BankSetupMap.read call im.data above (by omega) right,Nat.le_trans call.stack above⟩
  rw [width]
  omega

theorem prepared (im : Images s q rt b) (lay : Layout q b) (stage : DefaultPendingAllocation.Staged s t q rt b) :
    DefaultPendingFields.Data t q b :=
  ⟨stage.1.signer,
   parent (q:=q) im.low im.d lay.d stage.2,
   parent (q:=q) im.low im.m lay.m stage.2,
   parent (q:=q) im.low im.st lay.st stage.2,
   parent (q:=q) im.low im.risk lay.risk stage.2,
   parent (q:=q) im.low im.ma lay.ma stage.2,
   parent (q:=q) im.low im.ip lay.ip stage.2,
   parent (q:=q) im.low im.l lay.l stage.2,
   parent (q:=q) im.low im.r lay.r stage.2⟩

theorem kept (lay : Layout q b) (call : Call s t q.g q.dst 198) (j : Ptr)
    (hi : s.stackSp.toNat ≤ j.toNat) (far : (dataPtr q.dst).toNat+198 ≤ j.toNat) : t.mem j = s.mem j := by
  have l := lay.left
  have key := lay.key
  have d := lay.target
  have o := lay.owner
  apply call.keep j hi
  unfold Outside inSpanNat
  rw [show (198:Ptr).toNat = 198 by rfl]
  constructor <;> omega

end Program.DefaultPendingSpace
