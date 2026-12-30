import MakerQuoteDepth

namespace Program.MakerQuoteSpace
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerQuoteRule (Order base)
open MakerQuoteDepth (size balance endAt)
open MakerRegionInput (ptr)
open MakerQuoteRoom (headroom)
variable {x : Bytes} {o : Order} {s : SvmState} {p side inv used : Ptr}

def enabled (mode : UInt8) (side inv used : Ptr) :=
  mode != 0 && side <= 1 && inv+100000000 <= 200000000 && used <= 100000000

def result (s : SvmState) (p side inv used : Ptr) (o : Order) : SvmStep Ptr :=
  let mode := s.readU8 (ptr p 190)
  let count := size s p side
  let depth := endAt s p side o
  let room := depth-used
  let left := headroom side inv (balance s p side) mode
  if enabled mode side inv used then
    if 0 < count && count <= 8 then
      if used < depth then
        if 0 < left && left <= 200000000 then .ok (if room < left then room else left) s
        else .err 6004 s
      else .err 6004 s
    else .err 6004 s
  else .err 6004 s

theorem test {α : Type} (b : Bool) (s : SvmState) (f : Unit → SolanaM α) :
    (SolanaM.require b 6004 >>= f) s =
      if b then f () s else .err 6004 s := by cases b <;> rfl

theorem run (s : SvmState) (p side inv used : Ptr) (o : Order) :
    MakerQuote.capacity (ptr p 190) (ptr p (base o)) side inv used s =
      result s p side inv used o := by
  have a : loadU8 (ptr p 190) 0 s = .ok (s.readU8 (ptr p 190)) s := by
    simp only [loadU8,UInt64.add_zero];rfl
  have b : (if side == 0 then loadU8 (ptr p 190) 44 else loadU8 (ptr p 190) 43) s =
      .ok (size s p side) s := by
    unfold size
    split
    · simp only [loadU8,rawLoadU8,show ptr p 190+44 = ptr p 234 from MakerShapeRead.shift p 190 44]
    · simp only [loadU8,rawLoadU8,show ptr p 190+43 = ptr p 233 from MakerShapeRead.shift p 190 43]
  have c : loadU64 (ptr p (base o)+((size s p side).toUInt64-1)*24) 0 s =
      .ok (endAt s p side o) s := by simp only [loadU64,UInt64.add_zero];rfl
  have d : (if side == 0 then loadU64 (ptr p 190) 35 else loadU64 (ptr p 190) 27) s =
      .ok (balance s p side) s := by
    unfold balance
    split
    · simp only [loadU64,rawLoadU64,show ptr p 190+35 = ptr p 225 from MakerShapeRead.shift p 190 35]
    · simp only [loadU64,rawLoadU64,show ptr p 190+27 = ptr p 217 from MakerShapeRead.shift p 190 27]
  rw [MakerQuote.capacity,MakerClock.bind a,test]
  by_cases dir : (side == 0) = true <;>
    simp only [dir,ite_true,ite_false,Bool.false_eq_true] at b d ⊢ <;>
    rw [MakerClock.bind b,test,MakerClock.bind c,test,MakerClock.bind d,test] <;>
    simp only [decide_eq_true_eq,result,enabled,headroom,dir,ite_true] <;> rfl

end Program.MakerQuoteSpace
