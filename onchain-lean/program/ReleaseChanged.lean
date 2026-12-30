import ReleaseLogClose

namespace Program.ReleaseChanged
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents EventBuffer FundBuffer
open ReleaseLogHeader ReleaseLogClose

/-! A mismatch is detected after preparing the header but before the
log. The comparison is of indexed status, not of the two raw tags. -/
def present (s : SvmState) (p : Ptr) := s.readU8 p == 1

def write (p ctx : Ptr) (indexed : Bool) : SolanaM Unit := do
  if indexed then
    memcpy (p+16+87) (ctx+240) 75
    memcpy (p+16+162) (ctx+328) 75
    ReleaseLogClose.finish p 237
  else
    storeU16 (p+16) 87 0
    ReleaseLogClose.finish p 89

def emit (ctx p : Ptr) : SolanaM Unit := do
  let indexed := (← loadU8 ctx 240) == 1
  SolanaM.require (indexed == ((← loadU8 ctx 328) == 1)) 6023
  write p ctx indexed

structure Input (s : SvmState) (ctx r : Ptr) (rec : Raw) : Prop where
  data : Source s r rec.data
  size : rec.data.length = 124
  room : 256 ≤ s.stackSp.toNat
  old : s.stackSp.toNat ≤ (ctx+240).toNat
  dest : s.stackSp.toNat ≤ (ctx+328).toNat

structure Result (s t : SvmState) (xs : Bytes) : Prop where
  event : GovernEmit.Emits s t xs
  level : t.stackSp.toNat+256 = s.stackSp.toNat

variable {s t : SvmState} {ctx r p v : Ptr} {rec : Raw} {xs ys : Bytes}

theorem parts (ctx r : Ptr) :
    Release.changed ctx r = (ReleaseLogHeader.header r >>= emit ctx) := by
  simp only [Release.changed,ReleaseLogHeader.header,ReleaseBuffer.beginEvent,emit,write,
    ReleaseLogClose.finish,GovernRole.assoc,CreateInvoke.pureBind]

theorem route (h : Input s ctx r rec) (ok : ReleaseLogHeader.header r s = .ok p t)
    (pre : Prefix 256 s t p (descriptor p v ++ bytes rec) 87) :
    Release.changed ctx r s =
      (SolanaM.require (present s (ctx+240) == present s (ctx+328)) 6023 >>= fun _ =>
        write p ctx (present s (ctx+240))) t := by
  have old : loadU8 ctx 240 t = .ok (s.readU8 (ctx+240)) t := by
    simp only [loadU8,rawLoadU8,SvmState.readU8,pre.frame.keeps _ h.old]
  have dest : loadU8 ctx 328 t = .ok (s.readU8 (ctx+328)) t := by
    simp only [loadU8,rawLoadU8,SvmState.readU8,pre.frame.keeps _ h.dest]
  rw [parts,CollectSequence.bind ok,emit,CollectSequence.bind old,CollectSequence.bind dest]
  rfl

theorem mismatch (h : Input s ctx r rec) (ne : present s (ctx+240) ≠ present s (ctx+328)) :
    ∃ t, Release.changed ctx r s = .err 6023 t ∧ GovernInput.Frame s t 256 := by
  obtain ⟨u,v,op,pre⟩ := built h.data h.size h.room
  refine ⟨u,?_,?_⟩
  · rw [route h op pre,show (present s (ctx+240) == present s (ctx+328)) = false from
      beq_eq_false_iff_ne.mpr ne]
    rfl
  · have level : u.stackSp.toNat+256 = s.stackSp.toNat := by
      rw [depth op,u64_sub_toNat_noWrap (by exact h.room)]
      change s.stackSp.toNat-256+256 = _
      have := h.room
      omega
    exact ⟨level,pre.frame.keeps,pre.frame.trace⟩

theorem run (h : Input s ctx r rec) (eq : present s (ctx+240) = present s (ctx+328))
    (live : present s (ctx+240) = true →
      Source s (ctx+240) xs ∧ Source s (ctx+328) ys ∧ xs.length = 75 ∧ ys.length = 75) :
    ∃ t, Release.changed ctx r s = .ok () t ∧
      Result s t (if present s (ctx+240) then bytes rec ++ xs ++ ys else bytes rec ++ [0,0]) := by
  obtain ⟨u,v,op,pre⟩ := built h.data h.size h.room
  have level : u.stackSp.toNat+256 = s.stackSp.toNat := by
    rw [depth op,u64_sub_toNat_noWrap (by exact h.room)]
    change s.stackSp.toNat-256+256 = _
    have := h.room
    omega
  have yes : SolanaM.require (present s (ctx+240) == present s (ctx+328)) 6023 u = .ok () u :=
    (require_ok_iff ..).mpr ⟨beq_iff_eq.mpr eq,rfl⟩
  rw [route h op pre,CollectSequence.bind yes]
  cases flag : present s (ctx+240)
  · obtain ⟨t,go,out,lev⟩ := inactive pre
    exact ⟨t,go,out,by rw [lev,level]⟩
  · obtain ⟨x,y,a,b⟩ := live flag
    obtain ⟨t,go,out,lev⟩ := indexed pre x y a b
    exact ⟨t,go,out,by rw [lev,level]⟩

end Program.ReleaseChanged
