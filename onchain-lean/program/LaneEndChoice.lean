import LaneEndRevision

namespace Program.LaneEndChoice
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open LaneEndFrame
variable {d : Loc} {x : Raw}

open LaneEndCounter

def claim (lane : Raw) := set (set lane 190 1 2) 142 8 0

def children (ma : Raw) := read ma.data 99 2

def parent (ma : Raw) := set ma 99 2 (children ma - 1)

def closed (pos : Raw) := set pos 44 1 1

def retired (lane : Raw) := set lane 190 1 0

def released (pos : Raw) := next (closed pos) 129

def allowed (ma pos : Raw) := 0 < children ma ∧ fits pos 129

theorem byteStep {a : Ptr} {n i : Nat} (im : At t a n x)
    (fit : i+1 ≤ n) (v : UInt8) :
    StoreImage.Updated t (t.writeU8 (a+UInt64.ofNat i) v) a (set x i 1 v.toNat).data ∧
      (set x i 1 v.toNat).data.length = n := by
  have room : i+1 ≤ x.data.length := im.size.symm ▸ fit
  have eq : encode 1 v.toNat = [v] := by
    simp [encode]
  refine ⟨?_,(LaneEndField.len room).trans im.size⟩
  rw [LaneEndWire.set,eq]
  exact StoreImage.byte im.image i v room

theorem keep (f : Frame s t d ma lane pos) :
    ∃ post, LaneEndSteps.keepClaim d.l t = .ok () post ∧ Frame s post d ma (claim lane) pos := by
  obtain ⟨out,len⟩ := byteStep (i:=190) f.book (by decide) 2
  have g := book f out len
  have fits : 142+8 ≤ (set lane 190 1 (2:UInt8).toNat).data.length := by omega
  have b := StoreImage.word g.book.image 142 0 fits
  exact ⟨_,rfl,book (x:=claim lane) g b ((LaneEndField.len fits).trans len)⟩

def start (s : SvmState) (d : Loc) (count : UInt16) :=
  ((s.writeU16 (d.m+99) (count-1)).writeU8 (d.l+190) 0).writeU8 (d.p+44) 1

theorem fields (f : Frame s t d ma lane pos)
    (yes : 0 < children ma) :
    Frame s (start t d (t.readU16 (d.m+99))) d (parent ma) (retired lane) (closed pos) := by
  have fit : 99+2 ≤ ma.data.length := by rw [f.margin.size];decide
  have count : (t.readU16 (d.m+99)).toNat = children ma := OwnerRead.read16 f.margin.image 99 fit
  have val : (t.readU16 (d.m+99)-1).toNat = children ma-1 := by
    rw [UInt16.toNat_sub_of_le,count,show (1:UInt16).toNat = 1 by rfl]
    rw [UInt16.le_iff_toNat_le,count,show (1:UInt16).toNat = 1 by rfl];omega
  have a := OwnerDual.half f.margin.image 99 (t.readU16 (d.m+99)-1) fit
  rw [val] at a
  have g := margin (x:=parent ma) f a ((LaneEndField.len fit).trans f.margin.size)
  obtain ⟨bl,bs⟩ := byteStep (i:=190) g.book (by decide) 0
  have h := book (x:=retired lane) g bl bs
  obtain ⟨cl,cs⟩ := byteStep (i:=44) h.position (by decide) 1
  exact position (x:=closed pos) h cl cs

theorem raw (t : SvmState) (d : Loc) :
    LaneEndSteps.retire d.m d.l d.p t =
      if t.readU16 (d.m+99) > 0 then Owner.bump d.p 129 (start t d (t.readU16 (d.m+99)))
      else .err 6010 t := by
  by_cases h : t.readU16 (d.m+99) > 0 <;>
    simp only [LaneEndSteps.retire,Bind.bind,SolanaM.bind,loadU16,rawLoadU16,SolanaM.require,
      h,decide_true,decide_false,Bool.false_eq_true,ite_true,ite_false] <;> rfl

theorem retire (f : Frame s t d ma lane pos) :
    (allowed ma pos ∧ ∃ post, LaneEndSteps.retire d.m d.l d.p t = .ok () post ∧
      Frame s post d (parent ma) (retired lane) (released pos)) ∨
    (¬allowed ma pos ∧ ∃ post, LaneEndSteps.retire d.m d.l d.p t = .err 6010 post ∧
      traceOf post = traceOf s) := by
  have size := f.position.size
  have eq : fits (closed pos) 129 ↔ fits pos 129 := by
    unfold fits closed
    rw [LaneEndField.same (by omega) (.inr (by decide))]
  have count : (t.readU16 (d.m+99)).toNat = children ma :=
    OwnerRead.read16 f.margin.image 99 (by rw [f.margin.size];decide)
  have cond : t.readU16 (d.m+99) > 0 ↔ 0 < children ma := by
    rw [gt_iff_lt,UInt16.lt_iff_toNat_lt,count,UInt16.toNat_zero]
  by_cases yes : 0 < children ma
  · rw [raw,ite_eq_left (cond.mpr yes)]
    have g := fields f yes
    rcases bump (i:=129) g.position (by decide) with ⟨room,u,ok,w⟩|⟨no,err⟩
    · exact .inl ⟨⟨yes,eq.mp room⟩,u,ok,position g w (LaneEndCounter.size g.position (by decide))⟩
    · exact .inr ⟨fun ok => no (eq.mpr ok.2),_,err,g.quiet⟩
  · rw [raw,ite_eq_right (mt cond.mp yes)]
    exact .inr ⟨fun ok => yes ok.1,_,rfl,f.quiet⟩

end Program.LaneEndChoice
