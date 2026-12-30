import TickBefore

namespace Program.TickPriorPage
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage Portfolio
open TickBefore TickMemberRead TickMemberWeight TickLocationImage

/-! The old page and cell calls remain explicit. Before those calls,
the record must identify exactly the recomputed side, page and offset. -/
def matchesRecord (s : SvmState) (r : Ptr) (loc : Venue.Tick.Location) :=
  s.readU8 (r+82) = loc.side ∧
  s.readU64 (r+83) = UInt64.ofNat (loc.page%2^64).toNat ∧
  s.readU8 (r+91) = UInt8.ofNat loc.offset ∧
  s.readU64 (r+92) = 1 ∧ 0 < s.readU64 (r+100)

def loaded (ctx r old : Ptr) : SolanaM Unit := do
  storeU64 old 19 (← loadU64 r 100)
  let a ← Tick.page ctx r old
  let cell ← Tick.cellAt a old
  SolanaM.require ((← loadU64 cell 4) == (← loadU64 old 19) &&
    (← loadU32 cell 0) > 0) 6023
  storeU64 ctx 416 a

variable {s t u : SvmState} {ctx r p layout width old : Ptr}
    {loc : Venue.Tick.Location} {raw : Raw} {x : Row}

theorem read (im : BytesAt t old (locationBytes loc)) :
    t.readU8 (old+1) = loc.side ∧
    t.readU64 (old+2) = UInt64.ofNat (loc.page%2^64).toNat ∧
    t.readU8 (old+10) = UInt8.ofNat loc.offset := by
  let data := Cross.enc 8 loc.page
  let tail := [UInt8.ofNat loc.offset] ++ encode 8 1
  change BytesAt t old ([1,loc.side] ++ data ++ [UInt8.ofNat loc.offset] ++ encode 8 1) at im
  rw [List.append_assoc,List.append_assoc] at im
  change BytesAt t old ([1,loc.side] ++ (data ++ tail)) at im
  have n : data.length = 8 := Wire.width ..
  have len : ([1,loc.side] ++ (data ++ tail)).length = 19 := by simp [n,tail,Wire.width]
  have a := im.data 1 (by rw [len];decide)
  have b := OwnerImage.read64 im 2 (by rw [len];decide)
  have c := im.data 10 (by rw [len];decide)
  rw [List.getElem_append_left (by simp : 1 < [1,loc.side].length)] at a
  rw [List.getElem_append_right (by simp),List.getElem_append_right (by simp [n])] at c
  simp only [n] at c
  rw [Wire.read,List.drop_left' (by rfl : [1,loc.side].length = 2),List.take_left' n] at b
  unfold data Cross.enc at b
  rw [roundTrip _ _ (by change (loc.page%256^8).toNat < 256^8;omega)] at b
  have num := congrArg UInt64.ofNat b
  rw [UInt64.ofNat_toNat,show (256:Int)^8 = 2^64 by decide] at num
  exact ⟨a,num,c⟩

def gate (r old : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU8 r 82) == (← loadU8 old 1) &&
    (← loadU64 r 83) == (← loadU64 old 2) && (← loadU8 r 91) == (← loadU8 old 10) &&
    (← loadU64 r 92) == 1 && (← loadU64 r 100) > 0) 6023

theorem splitOp (ctx r : Ptr) :
    TickBefore.indexed ctx r = (gate r (ctx+240) >>= fun _ => loaded ctx r (ctx+240)) := by
  simp only [gate,loaded,GovernRole.assoc]
  rfl

theorem guard (im : BytesAt t old (locationBytes loc)) (r : Ptr) :
    (matchesRecord t r loc → gate r old t = .ok () t) ∧
      (¬ matchesRecord t r loc → gate r old t = .err 6023 t) := by
  obtain ⟨side,page,offset⟩ := read im
  have go : ((t.readU8 (r+82) == loc.side) &&
      (t.readU64 (r+83) == UInt64.ofNat (loc.page%2^64).toNat) &&
      (t.readU8 (r+91) == UInt8.ofNat loc.offset) && (t.readU64 (r+92) == 1) &&
      (t.readU64 (r+100) > 0)) = true ↔ matchesRecord t r loc := by
    simp only [matchesRecord,Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,and_assoc,gt_iff_lt]
  simp only [gate,loadU8,rawLoadU8,loadU64,rawLoadU64,Bind.bind,SolanaM.bind,side,page,offset]
  exact ⟨fun yes => by rw [go.mpr yes];rfl,
    fun no => by rw [Bool.eq_false_iff.mpr (mt go.mp no)];rfl⟩

def location (raw : Raw) (x : Row) (width : Ptr) :=
  Venue.Tick.atTick (member x.leg (word raw 45) (word raw 149)) width.toNat

theorem prior (h : Inputs s ctx r p layout width raw x)
    (op : make ctx p (word raw 45) width s = .ok () t)
    (record : current s r raw x) (live : orders raw = false ∧ x.leg.q ≠ 0) :
    (matchesRecord t r (location raw x width) →
      Tick.before ctx r p layout s = loaded ctx r (ctx+240) t) ∧
    (¬ matchesRecord t r (location raw x width) →
      Tick.before ctx r p layout s = .err 6023 t) := by
  have id := (TickMemberTag.indexed ..).mpr live
  have tag : s.readU8 (r+81) = 1 := record.1.symm.trans id
  have data := (TickMemberImage.decision (original h.pos h.widthOk) (word raw 45)).2.2.1 t op
  have atOld : BytesAt t (ctx+240) (locationBytes (location raw x width)) := by
    have fields := data.2
    simp only [live.1,Bool.false_eq_true,ite_false,ite_eq_right live.2] at fields
    exact fields.2.2
  have gateOk := guard atOld r
  rewrite [classified h op,id,tag,ite_eq_left (by simp : (1:UInt8) = 1 ∧
    ((1:UInt8) = 2 → WideMemory.value s (r+92) = 0)),ite_eq_left (show (1:UInt8) = 1 by rfl),splitOp]
  exact ⟨fun ok => CollectSequence.bind (gateOk.1 ok) _,fun bad =>
    CollectSequence.refused (gateOk.2 bad) _⟩

theorem cell (ctx r old : Ptr) (t u : SvmState) :
    loaded ctx r old t = .ok () u ↔
      let w := t.writeU64 (old+19) (t.readU64 (r+100))
      ∃ a v c z, Tick.page ctx r old w = .ok a v ∧ Tick.cellAt a old v = .ok c z ∧
        z.readU64 (c+4) = z.readU64 (old+19) ∧ 0 < z.readU32 c ∧
        u = z.writeU64 (ctx+416) a := by
  simp only [loaded,bind_ok_iff,OwnerContext.one,loadU64,rawLoadU64,loadU32,rawLoadU32,
    storeU64,rawStoreU64,SvmStep.ok.injEq,require_ok_iff,UInt64.add_zero]
  simp only [Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,gt_iff_lt]
  grind

end Program.TickPriorPage
