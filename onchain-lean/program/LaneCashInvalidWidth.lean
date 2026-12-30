import LaneCashPrevious

namespace Program.LaneCashInvalidWidth
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts)
open LaneCashPrior (orders)
open LaneCashPayRun (Refusal)
open CollectSequence (bind refused)
open TickMemberFunds (allowed Room)
open TickMemberWeight (Words)
open LaneCashPast (sound)
open LaneCashMemberWords (qty)
open TickMemberFrame (Separate)
open LaneCashOrigin (Source sized)
open Venue.Release (leg)
open LaneCashPriorImage (make)
open TickMemberLive (live)
open TickMemberRoute (branch)
variable {s t u : SvmState} {ctx ip r layout w c f dst q : Ptr} {a : Accounts}
    {leg0 : Rivalt.Risk.Leg}

theorem locate (s : SvmState) (dst : Ptr) (bad : ¬(0 < w.toNat ∧ w.toNat ≤ 10^15)) :
    Tick.locate dst w s = .err 6021 s := by
  have fail : SolanaM.require (w > 0 && w <= 1000000000000000) 6021 s = .err 6021 s := by
    have f : (w > 0 && w <= 1000000000000000) = false := by
      apply Bool.eq_false_iff.mpr
      rw [ne_eq,Bool.and_eq_true,decide_eq_true_eq,decide_eq_true_eq,gt_iff_lt,UInt64.lt_iff_toNat_lt,
        UInt64.le_iff_toNat_le]
      exact bad
    rw [f];rfl
  exact refused fail _

theorem reject (space : Room s dst) (above : dst.toNat+83 ≤ ip.toNat) (fit : ip.toNat+157 ≤ 2^64)
    (sep : Separate s ip r) (words : Words s dst ip r leg0)
    (ok : allowed c (s.readU64 (ip+149))) (qty : TickIndex.lots (s.readU64 (ip+57)) = leg0.q)
    (active : leg0.q ≠ 0) (no : (s.readU32 (ip+145) != 0) = false)
    (bad : ¬(0 < w.toNat ∧ w.toNat ≤ 10^15)) :
    ∃ u, Tick.memberImage dst ip r c w s = .err 6021 u ∧ traceOf u = traceOf s := by
  obtain ⟨room,low,cap⟩ := space
  obtain ⟨t,clear,out⟩ := TickMemberClear.run s cap c
  have fr := out.frame
  have d := fr.level
  have pos : (ip+145).toNat = ip.toNat+145 := u64_add_ofNat_toNat_noWrap (k:=145) (by omega)
  have same : t.readU32 (ip+145) = s.readU32 (ip+145) :=
    MemBytes.readU32_of_mem_eq (by omega) (fun j _ _ => fr.keep j (by omega) (by omega))
  have room' : Room t dst := ⟨by omega,by omega,cap⟩
  obtain ⟨u,step,last,_,_⟩ := TickMemberActive.run room' (TickMemberFrame.advance fr sep)
    (TickMemberFrame.words fr sep words) ok qty
  refine ⟨u,?_,last.quiet.trans fr.quiet⟩
  rw [TickMemberRoute.route clear ok rfl rfl same,branch,no]
  simp only [Bool.false_eq_true,ite_false,TickMemberImage.zero,qty,ite_eq_right active]
  rw [live,bind step,locate _ _ bad]

theorem invalid (h : Source s ctx ip r layout a) (ok : sound a) (bad : ¬sized a) :
    Refusal s (Tick.before ctx r ip layout) := by
  have above := h.below
  have sep := h.apart
  have endAt := h.after
  have cap := r.toNat_lt
  have d : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k:=240) (by omega)
  have off : orders a = false := Bool.eq_false_iff.mpr
    (fun yes => bad (LaneCashPriorIdle.width (.inl yes)))
  have nz : (leg a.position).q ≠ 0 := fun flat => bad (LaneCashPriorIdle.width (.inr flat))
  have width : ¬(0 < (s.readU64 (layout+46)).toNat ∧ (s.readU64 (layout+46)).toNat ≤ 10^15) :=
    fun good => bad (fun _ _ => by rw [← h.width];exact good)
  obtain ⟨q,num,_⟩ := qty _ h.shape.position h.position
  obtain ⟨x,y⟩ := LaneCashOrigin.words h
  obtain ⟨u,no,tr⟩ := reject ⟨h.room,by omega,by omega⟩ (by omega) (by omega) x y
    (LaneCashOrigin.funds h ok) q nz (num.trans off) width
  have stop : make ctx ip layout s s = .err 6021 u := no
  exact ⟨6021,u,by rw [LaneCashPriorImage.route,refused stop],tr⟩

end Program.LaneCashInvalidWidth
