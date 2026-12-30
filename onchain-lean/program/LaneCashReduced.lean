import LaneCashCellCount

namespace Program.LaneCashReduced
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open TickDelta (leave)
open TickPost (FitsCell)
open WideDivide (pack)
open CollectSequence (bind)
open GovernInput (Frame)
open TickCell (cell)
open FundSigned (representable)
open LaneCashCellCopy (Prepared)
open LaneCashSubtract (Bounds subtract)
open TickAdjust (Words)
open LaneCashCellCount (Input)
variable {s t u v : SvmState} {p m w b : Ptr} {c d : Venue.Tick.Cell} {x : Venue.Tick.Member}
    {n : UInt32}

def dropOne (b p m : Ptr) (n : UInt32) : SolanaM Unit := do
  storeU32 b 0 (n-1)
  subtract b p m

def trim (c : Venue.Tick.Cell) : Venue.Tick.Cell := {c with whole := 0}

theorem count (h : Input s p m c x) :
    (s.readU32 p-1).toNat = (leave c x).count := by
  obtain ⟨_,im⟩ := h.current
  have eq : (s.readU32 p).toNat = c.count := congrArg Venue.Tick.Cell.count im
  have pos := h.pos
  rw [UInt32.toNat_sub_of_le _ _ (UInt32.le_iff_toNat_le.mpr (by rw [UInt32.toNat_one];omega)),
    UInt32.toNat_one,eq]
  rfl

theorem decode (words : Words s b d) (fits : FitsCell d) (cnt : (s.readU32 b).toNat = d.count)
    (gen : (s.readU64 (b+4)).toNat = d.generation) : cell s b 0 = trim d := by
  have cash : (pack d.cash : Int) = d.cash := by
    rw [FundSigned.cast,Int.emod_eq_of_lt fits.cash.1 fits.cash.2]
  rw [cell,cnt,gen,words.qty,words.wt,words.funds,representable _ fits.qty,
    representable _ fits.weight,cash]
  rfl

theorem run (h : Input s p m c x) (copy : Prepared s t p b) (cash : x.cash ≤ c.cash) :
    ∃ u, dropOne b p m (s.readU32 p) t = .ok () u ∧ Frame s u 64 ∧
      u.stackSp = b ∧ cell u b 0 = trim (leave c x) := by
  obtain ⟨w,im⟩ := h.current
  have lev := copy.frame.level
  rw [copy.address] at lev
  have high := h.above
  have top := m.toNat_lt
  obtain ⟨v,put,mid,ct⟩ := LaneCashCellCount.update h copy (s.readU32 p-1)
  obtain ⟨_,old,fields⟩ := LaneCashCellCount.unchanged h mid.frame
  have bounds : Bounds b p m := ⟨by omega,h.sep,h.room.fits⟩
  obtain ⟨u,step,fr,out⟩ := LaneCashSubtract.run bounds old fields
  refine ⟨u,by rw [dropOne,bind put,step],⟨by rw [fr.level];exact mid.frame.level,?_,
    fr.trace.trans mid.frame.trace⟩,fr.level.trans mid.address,?_⟩
  · intro j ge
    exact (fr.keep j (by omega)).trans (mid.frame.keep j ge)
  · refine decode out (LaneCashRemainder.fits h.valid h.limits cash) ?_ ?_
    · have eq : u.readU32 b = v.readU32 b :=
        MemBytes.readU32_of_mem_eq (by omega) (fun j _ _ => fr.keep j (by omega))
      rw [eq,ct,count h]
    · have off : (b+4).toNat = b.toNat+4 := u64_add_ofNat_toNat_noWrap (k:=4) (by omega)
      have eq : u.readU64 (b+4) = v.readU64 (b+4) :=
        MemBytes.readU64_of_mem_eq (by omega) (fun j _ _ => fr.keep j (by omega))
      rw [eq,mid.generation]
      exact congrArg Venue.Tick.Cell.generation im

end Program.LaneCashReduced
