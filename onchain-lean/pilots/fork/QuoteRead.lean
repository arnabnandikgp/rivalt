import LeanSVM.Verify.ReplyCheck
import LeanSVM.Verify.MemBytes

/-! A complete reply belongs to the current invocation. Both the key and
the payload are compared against input bytes from before the reply copy. -/
set_option autoImplicit false
namespace Pilot.QuoteGuard
open LeanSVM LeanSVM.Verify

structure ReplyLayout (buf maker leg : Ptr) : Prop where
  program : buf.toNat + 392 ≤ maker.toNat
  request : buf.toNat + 392 ≤ leg.toNat
  keyFits : maker.toNat + 32 ≤ 2 ^ 64
  legFits : leg.toNat + 174 ≤ 2 ^ 64

private theorem positive {a : Ptr} (h : 0 < a.toNat) : a ≠ 0 := by
  intro eq
  rw [eq] at h
  exact Nat.lt_irrefl 0 h

private theorem add {p i : Ptr} (h : p.toNat + i.toNat < 2 ^ 64) :
    (p + i).toNat = p.toNat + i.toNat := by
  rw [UInt64.toNat_add, Nat.mod_eq_of_lt h]

theorem copy_reply {s t : SvmState} {buf maker leg : Ptr} (layout : ReplyLayout buf maker leg)
    (size : s.returnData.length < 2 ^ 64)
    (get : sysGetReturnData (buf + 184) 166 (buf + 352) s = .ok 166 t) :
    s.returnData.length = 166 ∧
    t.readBytes (buf + 184) 166 = s.returnData ∧
    t.readBytes (buf + 352) 32 = pad32 s.returnDataProgramId ∧
    t.readBytes maker 32 = s.readBytes maker 32 ∧
    t.readBytes (leg + 8) 166 = s.readBytes (leg + 8) 166 := by
  obtain ⟨kp, lp, kf, lf⟩ := layout
  have length : s.returnData.length = 166 := (ReplyCheck.count get size).symm
  have body : (buf + 184).toNat = buf.toNat + 184 := add (by change buf.toNat + 184 < _; omega)
  have prog : (buf + 352).toNat = buf.toNat + 352 := add (by change buf.toNat + 352 < _; omega)
  have req : (leg + 8).toNat = leg.toNat + 8 := add (by change leg.toNat + 8 < _; omega)
  have copied := (sysGetReturnData_spec (buf + 184) 166 (buf + 352) s).2.2.2
  simp only [length, show (166 : UInt64).toNat = 166 from rfl, Nat.min_self] at copied
  obtain ⟨v, rv, data, key, frame⟩ :=
    copied (by decide) (positive (by omega)) (positive (by omega)) (.inl (by omega)) (by omega) (by omega)
  have eq : v = t := by
    change sysGetReturnData _ _ _ _ = .ok 166 v at rv
    rw [get] at rv
    cases rv
    rfl
  subst v
  rw [← length, List.take_length, length] at data
  refine ⟨length, data, key, ?_, ?_⟩
  · exact SvmState.readBytes_eq_of_mem_eq t s maker 32 kf fun x h _ =>
      frame x (.inr (by omega)) (.inr (by omega))
  · exact SvmState.readBytes_eq_of_mem_eq t s (leg + 8) 166 (by omega) fun x h _ =>
      frame x (.inr (by omega)) (.inr (by omega))

theorem price_kept {t u : SvmState} {buf leg : Ptr}
    (room : buf.toNat + 392 ≤ 2 ^ 64)
    (cmp : sysMemcmp (buf + 184) (leg + 8) 166 (buf + 384) t = .ok () u) :
    u.readU64 (buf + 184 + 142) = t.readU64 (buf + 184 + 142) := by
  have x : (buf + 184).toNat = buf.toNat + 184 := add (by change buf.toNat + 184 < _; omega)
  have y : (buf + 184 + 142).toNat = (buf + 184).toNat + 142 :=
    add (by change (buf + 184).toNat + 142 < _; omega)
  have z : (buf + 384).toNat = buf.toNat + 384 := add (by change buf.toNat + 384 < _; omega)
  unfold sysMemcmp at cmp
  split at cmp <;> cases cmp
  exact MemBytes.readU64_writeU32_disj _ _ _ _ (by omega) (by omega) (.inl (by omega))

/-- Empty or stale data from an earlier call cannot witness a successful read.
The handler of this exact invocation must have supplied these bytes. -/
theorem current_reply {s t : SvmState} {buf : Ptr}
    (call : sysInvokeSignedC buf (buf + 72) 2 0 0 s = .ok 0 t)
    (full : t.returnData.length = 166) :
    s.cpiReturnDataHandler s.mem (decodeCpiInvocation s.mem buf (buf + 72) 2 0 0
      s.callerProgramId s.txDataAllocated s.callerSlotPrivileges
      s.slot s.epochStartTimestamp s.epoch s.leaderScheduleEpoch s.unixTimestamp s.rent s.callerSlots) =
        some (t.returnDataProgramId, t.returnData) := by
  have spec := sysInvokeSignedC_returnData_spec _ _ _ _ _ _ _ call
  have ne : t.returnData ≠ [] := fun h => by rw [h] at full; contradiction
  cases h : s.cpiReturnDataHandler s.mem (decodeCpiInvocation s.mem buf (buf + 72) 2 0 0
      s.callerProgramId s.txDataAllocated s.callerSlotPrivileges
      s.slot s.epochStartTimestamp s.epoch s.leaderScheduleEpoch s.unixTimestamp s.rent s.callerSlots) with
  | none => exact False.elim (ne (spec.2.1 h).1)
  | some pair =>
    obtain ⟨pid, data⟩ := pair
    have got := spec.2.2 pid data h
    have present : data ≠ [] := fun empty => ne (got.1 empty).1
    rw [(got.2 present).1, (got.2 present).2]

end Pilot.QuoteGuard
