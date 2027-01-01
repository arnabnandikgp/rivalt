import LaneStartBudgetLog
import LaneEndFinish

namespace Program.LaneStartFields
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Governance (field asBytes)
open LaneStartWire LaneEndWire
open ProducerRegistration (allocated)
variable {rt : FirmWriteRule.Runtime} {r k pos lane book price : Raw} {lb : UInt8} {lots : Nat}

abbrev cap (rt : FirmWriteRule.Runtime) (r k pos lane book price : Raw) (lb : UInt8) (lots : Nat) :=
  allocated rt lane (laneData r k pos book price lb lots)

theorem fields (wide : k.data.length = 83) :
    let l := cap rt r k pos lane book price lb lots
    field l 42 4 = field k 42 4 ∧ field l 46 32 = asBytes pos.account.key ∧
    field l 142 8 = encode 8 lots ∧ field l 150 8 = encode 8 0 ∧
    field l 166 8 = encode 8 1 ∧ byte l 190 = 1 := by
  have a : (field k 42 4).length = 4 := by simp [field,wide]
  have tag : FirmWriteRule.laneTag.length = 8 := rfl
  dsimp only [cap,allocated,laneData]
  generalize eq : field k 42 4 = mid at a ⊢
  simp (disch := simp [a,tag,width]) [List.drop_eq_nil_of_le,field,byte,List.drop_append,Wire.read,a,tag,asBytes,width]
  rfl

open LaneEndBudgetFields LaneEndField
open LaneStartRule (Capital Terms allocate)
open LaneEndRule (State)
variable {b m : Raw} {x : Capital} {q : Terms} {y : State}
    {session shard prior seq : Nat} {ledger : LaneEndCredit.Ledger}
    (ok : allocate x q session shard prior seq ledger = some y)

theorem cashField (m : Raw) (pb : UInt8) (amount : Nat)
    (bound : amount < 2^64) : read (positionData m k pb amount) 45 8 = amount := by
  have tag : isoTag.length = 8 := rfl
  simp (disch := simp [tag,width]) [positionData,Wire.read,List.drop_append,
    List.drop_eq_nil_of_le,tag,asBytes,width,roundTrip 8 amount bound]

include ok
theorem margin (sz : m.data.length = 1698) :
    (writeMargin m y).data.length = 1698 ∧
    read (writeMargin m y).data 101 8 = y.marginSeq ∧
    read (writeMargin m y).data 83 8 = y.money.root ∧
    read (writeMargin m y).data 99 2 = y.children := by
  have a : 83+8 ≤ m.data.length := by omega
  have h : 99+2 ≤ (set m 83 8 y.money.root).data.length := by rw [len a];omega
  have c : 101+8 ≤ (set (set m 83 8 y.money.root) 99 2 y.children).data.length :=
    by rw [len h,len a];omega
  obtain ⟨_,_,_,_,_,_,_,_,_,rev,_,children⟩ := LaneStartRule.capacity ok
  have cash : y.money.root < 2^64 :=
    Nat.lt_of_le_of_lt (LaneStartRule.cash ok).2.2.2.2.1 (by decide)
  rw [writeMargin,len c,len h,len a,store c rev,same c (.inl (by decide)),
    same h (.inl (by decide)),store a cash,same c (.inl (by decide)),store h children]
  simp [sz]

theorem budget (ms : m.data.length = 1698) (bs : b.data.length = 76) (wide : k.data.length = 83)
    (slot amount : Ptr) (paid : amount.toNat = y.money.lane) :
    let l := cap rt r k pos lane book price lb y.baseLimit
    LaneStartBudgetLog.payload slot amount (writeBudget b y) (writeMargin m y) l =
      LaneEndEvents.budgetEvent slot b m l pos y := by
  obtain ⟨_,risk,used⟩ := capacity bs (LaneStartRule.capacity ok).2.2.2.2.2.1
  obtain ⟨_,id,limit,hold,seqNo,active⟩ := fields (rt:=rt) (r:=r) (pos:=pos) (lane:=lane)
    (book:=book) (price:=price) (lb:=lb) (lots:=y.baseLimit) wide
  have domain : field (writeMargin m y) 10 32 = field m 10 32 :=
    sliceEq (by rw [(margin ok ms).1];decide) (by omega) (marginPrefix ms y (by decide))
  obtain ⟨live,_,_,_,one,_,_,_,_,_,_,reserved,_⟩ := LaneStartRule.empty ok
  dsimp only [LaneStartBudgetLog.payload,LaneEndEvents.budgetEvent]
  rw [domain,id,seqNo,risk,active,limit,hold,used,paid,one,live,reserved]
  rfl

end Program.LaneStartFields
