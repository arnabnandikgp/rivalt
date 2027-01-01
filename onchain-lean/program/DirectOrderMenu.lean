import DirectOrder
import RankValidate
import FillCheckRule

namespace Program.DirectOrderMenu
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind)
open FillIntentRows (Shape count)
open DirectOrder (offset inspect)
variable {s t : SvmState} {p len n : Ptr} {msg : Bytes}

def start (msg : Bytes) := 116 + count msg * 44

def Submitted (msg : Bytes) :=
  RankValidate.Terms (msg.drop (start msg)) (count msg) (Wire.read msg 40 8)

theorem width (fit : Shape msg) (num : n.toNat = count msg) (size : len.toNat = msg.length) :
    (offset n).toNat = start msg := by
  have hi := fit.1
  have limit := len.toNat_lt
  have mul : (n*44).toNat = n.toNat*44 := by
    rw [UInt64.toNat_mul]
    change n.toNat*44%2^64 = _
    exact Nat.mod_eq_of_lt (by omega)
  rw [offset,u64_add_toNat_noWrap (by rw [mul];change 116+_ < _;omega),mul,num]
  rfl

theorem complete (im : BytesAt s p msg) (fit : Shape msg)
    (num : n.toNat = count msg) (size : len.toNat = msg.length) :
    inspect p len n s = .ok () t ↔ Submitted msg ∧ t = s := by
  have hi : start msg ≤ msg.length := fit.1
  have qty : (s.readU64 (p+40)).toNat = Wire.read msg 40 8 := read64 im 40
    (by unfold start at hi;omega)
  have width := width fit num size
  have ptr : p+offset n = PackedBytes.atOffset p (start msg) := by
    rw [PackedBytes.atOffset,← width,UInt64.ofNat_toNat]
  have moved := RouteAccepted.part im (start msg) hi
  rw [← ptr] at moved
  have room : (len-offset n).toNat = (msg.drop (start msg)).length := by
    rw [u64_sub_toNat_noWrap (by omega),width,size,List.length_drop]
  rw [inspect,bind (RouteRule.wordLoad ..),RankValidate.complete moved room,num,qty]
  rfl

end Program.DirectOrderMenu
