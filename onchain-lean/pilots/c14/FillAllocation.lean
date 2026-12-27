import FillRead

/-! The witness for the allocation consists of the actual asks and scratch
writes. The minimum is with respect to three pairs under unit capacity. -/
set_option autoImplicit false
set_option maxRecDepth 8192
set_option maxHeartbeats 650000
namespace Pilot.FillPolicy
open LeanSVM LeanSVM.Verify Pilot.Fill

def setLots (ctx x y z : Ptr) : SolanaM Unit := do
  storeU64 ctx 40 x
  storeU64 ctx 48 y
  storeU64 ctx 56 z

def settlePlan (input ix ctx a b c x y : Ptr) : SolanaM UInt64 := do
  let z := 2 - x - y
  let gross := cost a b c x y
  let fee := routeFee gross
  SolanaM.require (gross <= 208 && accepts gross 0 fee (← loadU64 ix 64) (← loadU64 ix 56)) 6026
  let cash ← loadU64 (input + 116392) 45
  let held ← loadU64 (input + 116392) 137
  let loss := if gross > 196 then gross - 196 else 0
  SolanaM.require (fits cash held fee (20 + loss)) 6026
  SolanaM.require (held == 0 && (x == 0 || (← loadU64 (input + 147968) 137) == 0) &&
    (y == 0 || (← loadU64 (input + 315696) 137) == 0) &&
    (z == 0 || (← loadU64 (input + 483424) 137) == 0)) 6012
  setLots ctx x y z
  return gross

def Terms (s t : SvmState) (input ix ctx a b c x y g : Ptr) : Prop :=
  let z := 2 - x - y
  let r := input + 116392
  let cash := (s.readU64 (r + 45)).toNat
  Pair x y z ∧ setLots ctx x y z s = .ok () t ∧
    g.toNat = x.toNat * a.toNat + y.toNat * b.toNat + z.toNat * c.toNat ∧
    (x = 1 → a.toNat ≤ 104) ∧ (y = 1 → b.toNat ≤ 104) ∧ (z = 1 → c.toNat ≤ 104) ∧
    194 ≤ g.toNat ∧ g.toNat ≤ 208 ∧ routeFee g = 1 ∧
    1 ≤ (s.readU64 (ix + 64)).toNat ∧ g.toNat + 1 ≤ (s.readU64 (ix + 56)).toNat ∧
    21 + (g.toNat - 196) ≤ cash ∧ s.readU64 (r + 137) = 0 ∧
    (x = 1 → s.readU64 (input + 147968 + 137) = 0) ∧
    (y = 1 → s.readU64 (input + 315696 + 137) = 0) ∧
    (z = 1 → s.readU64 (input + 483424 + 137) = 0)

local macro "read64 " h:ident : tactic =>
  `(tactic|
    (have rr := (bind_ok_iff ..).mp $h; clear $h; obtain ⟨val, st, rd, $h⟩ := rr
     obtain ⟨ev, es⟩ := (loadU64_ok_iff ..).mp rd
     subst st val))

local macro "test_ok " h:ident " as " cond:ident : tactic =>
  `(tactic|
    (have rr := (bind_ok_iff ..).mp $h; clear $h; obtain ⟨val, st, rd, $h⟩ := rr
     obtain ⟨$cond, es⟩ := (require_ok_iff ..).mp rd
     subst st))

private theorem margin {g fee cash held : UInt64}
    (low : 194 ≤ g.toNat) (high : g.toNat ≤ 208) (eq : fee = routeFee g)
    (fit : fits cash held fee (20 + (if g > 196 then g - 196 else 0)) = true) :
    fee = 1 ∧ 21 + (g.toNat - 196) ≤ cash.toNat := by
  have round := fee_rounding g (by omega)
  dsimp only at round
  have one : fee.toNat = 1 := by rw [eq]; omega
  refine ⟨UInt64.toNat_inj.mp one, ?_⟩
  rw [fits_iff] at fit
  have t : (20 : UInt64).toNat = 20 := rfl
  have u : (196 : UInt64).toNat = 196 := rfl
  split at fit
  · rename_i gt
    rw [UInt64.toNat_add, UInt64.toNat_sub_of_le _ _ (UInt64.le_of_lt gt), Nat.mod_eq_of_lt (by omega)] at fit
    omega
  · rename_i le
    simp only [GT.gt, UInt64.lt_iff_toNat_lt] at le
    rw [UInt64.add_zero] at fit
    omega

theorem admitted {input ix ctx a b c x y g : Ptr} {s t : SvmState}
    (ha : Price a) (hb : Price b) (hc : Price c) (pair : Pair x y (2-x-y))
    (h : settlePlan input ix ctx a b c x y s = .ok g t) : Terms s t input ix ctx a b c x y g := by
  unfold settlePlan at h
  iterate 2 read64 h
  test_ok h as limit
  iterate 2 read64 h
  test_ok h as held
  iterate 3 read64 h
  test_ok h as free
  obtain ⟨u, v, writes, done⟩ := (bind_ok_iff ..).mp h
  cases u
  obtain ⟨eg,et⟩ := (pure_ok_iff ..).mp done
  subst v
  simp only [Bool.and_eq_true, decide_eq_true_eq] at limit
  obtain ⟨low,total,ax,by_,cz⟩ := selected ha hb hc pair limit.1
  have high : (cost a b c x y).toNat ≤ 208 := UInt64.le_iff_toNat_le.mp limit.1
  obtain ⟨one,room⟩ := margin low high rfl held
  have limits := (accepts_iff ..).mp limit.2
  rw [one, UInt64.toNat_one, UInt64.toNat_zero, Nat.add_zero] at limits
  simp only [Bool.and_eq_true, Bool.or_eq_true, beq_iff_eq] at free
  rw [eg]
  refine ⟨pair, writes, total, ax, by_, cz, low, high, one, limits.1, limits.2, room,
    free.1.1.1, ?_, ?_, ?_⟩
  · intro eq
    exact free.1.1.2.resolve_left (by rw [eq]; decide)
  · intro eq
    exact free.1.2.resolve_left (by rw [eq]; decide)
  · intro eq
    exact free.2.resolve_left (by rw [eq]; decide)


def Chosen (s t : SvmState) (input ix ctx kind g : Ptr) : Prop :=
  ∃ a b c x y,
    ask (input + 126800) (input + 273144) (input + 284104) (ix + 124) ctx s = .ok a s ∧
    ask (input + 294528) (input + 440872) (input + 451832) (ix + 168) ctx s = .ok b s ∧
    ask (input + 462256) (input + 504296) (input + 515256) (ix + 212) ctx s = .ok c s ∧
    Price a ∧ Price b ∧ Price c ∧ Terms s t input ix ctx a b c x y g ∧
    ((kind = 0 ∧ x = takeA a b c ∧ y = takeB a b c ∧
       g.toNat ≤ a.toNat + b.toNat ∧ g.toNat ≤ a.toNat + c.toNat ∧ g.toNat ≤ b.toNat + c.toNat) ∨
     (kind ≠ 0 ∧ x = s.readU64 (ix + 160) ∧ y = s.readU64 (ix + 204) ∧
       2 - x - y = s.readU64 (ix + 248)))

theorem chooseResult {input ix ctx kind g : Ptr} {s t : SvmState}
    (h : choose input ix ctx kind s = .ok g t) : Chosen s t input ix ctx kind g := by
  unfold choose at h
  obtain ⟨a,u,as_,h⟩ := (bind_ok_iff ..).mp h
  obtain ⟨e,ha⟩ := askPrice as_
  subst u
  obtain ⟨b,u,bs,h⟩ := (bind_ok_iff ..).mp h
  obtain ⟨e,hb⟩ := askPrice bs
  subst u
  obtain ⟨c,u,cs,h⟩ := (bind_ok_iff ..).mp h
  obtain ⟨e,hc⟩ := askPrice cs
  subst u
  iterate 3 read64 h
  by_cases isBest : kind = 0
  · simp only [beq_iff_eq, isBest, ↓reduceIte] at h
    test_ok h as valid
    have run : settlePlan input ix ctx a b c (takeA a b c) (takeB a b c) s = .ok g t := by
      simpa only [settlePlan, setLots, bind_assoc] using h
    have terms := admitted ha hb hc (best a b c).1 run
    exact ⟨a,b,c,_,_,as_,bs,cs,ha,hb,hc,terms,
      .inl ⟨isBest,rfl,rfl,minimum rfl rfl _ terms.2.2.1⟩⟩
  · simp only [beq_iff_eq, isBest, ↓reduceIte] at h
    test_ok h as valid
    obtain ⟨pair,z⟩ := explicitPair valid
    rw [← z] at pair
    have run : settlePlan input ix ctx a b c (s.readU64 (ix + 160)) (s.readU64 (ix + 204)) s = .ok g t := by
      simpa only [settlePlan, setLots, bind_assoc] using h
    have terms := admitted ha hb hc pair run
    exact ⟨a,b,c,_,_,as_,bs,cs,ha,hb,hc,terms,.inr ⟨isBest,rfl,rfl,z⟩⟩

end Pilot.FillPolicy
