import LaneCashOrigin
import MakerShapeRead

namespace Program.LaneCashPriorImage
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts)
open LaneCashPrior (origin orders)
open LaneCashPayRun (Refusal)
open LaneCashIdle (inactive)
open CollectSequence (bind refused)
open TickMemberImage (Image LocationOK)
open TickMemberTag (tag)
open WideMemory (value)
open LaneCashPast (sound)
open LaneCashOrigin (Source sized inputs original)
open TickBefore (indexed)
open Venue.Release (leg)
variable {s t : SvmState} {ctx ip r layout dst : Ptr} {a : Accounts}

def loc (a : Accounts) := Venue.Tick.atTick (origin a) (LaneCashPrior.width a)
def range (a : Accounts) := inactive a ∨ TickLocate.valid (loc a)
def category (a : Accounts) := tag (leg a.position) (orders a)
def matchesTag (a : Accounts) :=
  category a = byte a.execution 81 ∧ (category a = 2 → read a.execution.data 92 16 = 0)

def make (ctx ip layout : Ptr) (s : SvmState) :=
  Tick.memberImage (ctx+240) ip (ip+81) (s.readU64 (ip+45)) (s.readU64 (layout+46))

def Built (s t : SvmState) (ctx ip layout : Ptr) (a : Accounts) :=
  Image s t (ctx+240) (s.readU64 (ip+45)) (s.readU64 (ip+149)) (s.readU64 (layout+46))
    (leg a.position) (orders a)

theorem route (ctx r ip layout : Ptr) (s : SvmState) :
    Tick.before ctx r ip layout s = (do
      make ctx ip layout s
      TickBefore.check ctx r (← loadU8 (ctx+240) 0) : SolanaM Unit) s := by
  rw [Tick.before,bind (show loadU64 ip 45 s = .ok (s.readU64 (ip+45)) s by rfl),
    bind (show loadU64 layout 46 s = .ok (s.readU64 (layout+46)) s by rfl)]
  rfl

theorem decision (h : Source s ctx ip r layout a) (ok : sound a) (wd : sized a) :
    (range a ∧ ∃ t, make ctx ip layout s s = .ok () t ∧ Built s t ctx ip layout a) ∨
    (¬range a ∧ Refusal s (Tick.before ctx r ip layout)) := by
  have input := inputs h ok wd
  have fund := LaneCashOrigin.funds h ok
  have iff : LocationOK (leg a.position) (s.readU64 (ip+45)) (s.readU64 (ip+149))
      (s.readU64 (layout+46)) (orders a) ↔ range a := by
    rw [LocationOK,original h,h.width,range,inactive,or_assoc]
    rfl
  by_cases good : range a
  · exact Or.inl ⟨good,(TickMemberImage.decideLocation input fund).1 (iff.mpr good)⟩
  · obtain ⟨t,fail,tr⟩ := LaneCashMemberStop.invalid input fund (mt iff.mp good)
    have no : make ctx ip layout s s = .err 6021 t := fail
    exact Or.inr ⟨good,6021,t,by rw [route,refused no],tr⟩

theorem header (h : Source s ctx ip r layout a)
    (step : make ctx ip layout s s = .ok () t) (im : Built s t ctx ip layout a) :
    Tick.before ctx r ip layout s = (if category a = byte a.execution 81 ∧
        (category a = 2 → read a.execution.data 92 16 = 0) then
      if category a = 1 then indexed ctx r t else .ok () t
      else .err 6023 t) := by
  obtain ⟨kind,_,fr⟩ := TickMemberTag.classification im
  have sep := h.apart
  have cap := h.after
  have len := h.shape.execution
  have above := h.below
  have hi := r.toNat_lt
  have dst : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k:=240) (by omega)
  have record : BytesAt t r a.execution.data :=
    FundEvent.move h.record (fun j _ _ => fr.keep j (by omega) (.inr (by omega)))
  have rev : value t (r+92) = read a.execution.data 92 16 := WideMemory.read record 92 (by omega)
  have byteAt : t.readU8 (r+81) = byte a.execution 81 := by
    have eq : (t.readU8 (r+81)).toNat = read a.execution.data 81 1 :=
      MakerShapeRead.byteAt record 81 (by omega)
    rw [byte,← eq,UInt8.ofNat_toNat]
  rw [route,bind step,bind (show loadU8 (ctx+240) 0 t = .ok (category a) t by
    unfold category
    rw [← kind];simp only [loadU8,rawLoadU8,UInt64.add_zero]),TickBefore.validate,rev,byteAt]

end Program.LaneCashPriorImage
