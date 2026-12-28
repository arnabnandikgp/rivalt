import CollectScratch

namespace Program.CollectLimits
open LeanSVM LeanSVM.Verify Rivalt Venue Portfolio WideMemory GovernInput FundScratch
open WideDivide (pack)
open CollectContribution CollectPortfolio CollectScratch

/-! The debt and margin cells advance by exact contributions. The
loss cell remains unchanged until the signed marked amount is known. -/
variable {s t : SvmState} {p ctx slot r a : Ptr} {x : Row} {z : Sums} {i : Nat}

theorem debt (area : Area ctx slot r a) (f : Fields s slot r a x)
    (hx : Portfolio.valid x = true) (small : i < 16) (b : Bounded z i)
    (old : StoredSums s ctx z) :
    WideOperation.Writes s (Wide.add (ctx+80) (ctx+80) (r+48)) (ctx+80) (add z x).owed := by
  have out := WideOperation.add s (offsets area).fits.1 (ctx+80) (r+48)
  have lim := (bounds hx).1
  have hi := (bounds hx).2.1
  have exactD : pack (due x) = (due x).toNat := by unfold pack;omega
  rw [old.owed,f.debt,exactD] at out
  have fit := (fits (advance b hx) (by omega)).1
  change z.owed + (due x).toNat < 2^128 at fit
  rw [Nat.mod_eq_of_lt fit] at out
  exact out

theorem margin (o : Offsets ctx) (hx : Portfolio.valid x = true)
    (small : i < 16) (b : Bounded z i) (old : value s (ctx+96) = z.risk)
    (field : value s (p+16) = weight x) :
    WideOperation.Writes s (Wide.add (ctx+96) (ctx+96) (p+16)) (ctx+96) (add z x).risk := by
  have out := WideOperation.add s o.fits.2.1 (ctx+96) (p+16)
  have fit : z.risk + weight x < 2^128 := (fits (advance b hx) (by omega)).2.1
  rw [old,field,Nat.mod_eq_of_lt fit] at out
  exact out

theorem preserved {v : Nat} (o : Offsets ctx) (step : Stored s t (ctx+80) v)
    (old : StoredSums s ctx z) :
    value t (ctx+96) = z.risk ∧ value t (ctx+112) = z.losses := by
  obtain ⟨_,fm,fl⟩ := o.fits
  obtain ⟨_,_,_,_⟩ := o
  exact ⟨(step.other fm (.inl (by omega))).trans old.risk,
    (step.other fl (.inl (by omega))).trans old.losses⟩

theorem retained (o : Offsets ctx) (lo : p.toNat+32 ≤ ctx.toNat)
    (frame : Tail s t (p.toNat+32)) :
    value t (ctx+80) = value s (ctx+80) ∧ value t (ctx+96) = value s (ctx+96) ∧
      value t (ctx+112) = value s (ctx+112) := by
  obtain ⟨fd,fm,fl⟩ := o.fits
  obtain ⟨_,_,_,_⟩ := o
  exact ⟨unchanged fd (fun j i _ => frame.keep j (by omega)),
    unchanged fm (fun j i _ => frame.keep j (by omega)),
    unchanged fl (fun j i _ => frame.keep j (by omega))⟩

end Program.CollectLimits
