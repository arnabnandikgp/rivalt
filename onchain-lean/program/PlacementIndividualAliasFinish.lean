import PlacementIndividualAliasWalk
import PlacementIndividualAliasInsert
import PlacementCrossPrepare

namespace Program.PlacementIndividualAliasFinish
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind)
open PlacementSeekMask (Original)
open PlacementBankTail (count)
variable {s t u v w z : SvmState} {ctx p len q acc buf pid n a : Ptr}
    {xs : List SerializedAccSpec} {m d i : Nat}

open PlacementIndividualAliasBase (Base high)
open PlacementMarketMove (Room)
open PlacementCrossPrepare (finish)
open PlacementCrossWalk (walk)
open CollectRows (Book)
variable {b : Book} {target margin record listing gen : Ptr} {mid : UInt32}

theorem choose (room : Room b.p)
    (ok : (if target == 16 then PlacementInsert.insert b.p mid else (pure target : SolanaM Ptr)) t =
      .ok q u) (j : Ptr) (away : j.toNat < b.p.toNat+150 ∨ b.p.toNat+1698 ≤ j.toNat) :
    u.mem j = t.mem j := by
  split at ok
  · exact PlacementIndividualAliasInsert.keep room ok j away
  · have same := ((pure_ok_iff ..).mp ok).2
    rw [same]

theorem parts (ctx p target : Ptr) (mid : UInt32) :
    finish ctx p target mid =
      ((if target == 16 then PlacementInsert.insert p mid else (pure target : SolanaM Ptr)) >>=
        fun i => do
          storeU64 ctx 80 i
          loadU64 (PlacementInsert.ptr p i) 76) := by
  unfold finish
  split <;> rfl

theorem post (room : Room b.p) (hi : b.ctx.toNat+256 ≤ 0x400000000)
    (ok : finish b.ctx b.p target mid t = .ok gen u)
    (j : Ptr) (ctxBound : j.toNat < b.ctx.toNat+80 ∨ b.ctx.toNat+88 ≤ j.toNat)
    (away : j.toNat < b.p.toNat+150 ∨ b.p.toNat+1698 ≤ j.toNat) :
    u.mem j = t.mem j := by
  rw [parts,bind_ok_iff] at ok
  obtain ⟨q,v,op,tail⟩ := ok
  have first := choose (b:=b) room op j away
  have save : storeU64 b.ctx 80 q v = .ok () (v.writeU64 (b.ctx+80) q) := rfl
  rw [bind save,loadU64_ok_iff] at tail
  have pos : (b.ctx+80).toNat = b.ctx.toNat+80 := u64_add_ofNat_toNat_noWrap (k:=80) (by omega)
  rw [tail.2]
  exact (MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)).trans first

structure Result (s u : SvmState) (b : Book) (xs : List SerializedAccSpec) : Prop where
  bits : Original xs (u.readU64 (b.ctx+32))
  keep : ∀ j : Ptr, 0x400000000 ≤ j.toNat →
    (j.toNat < b.p.toNat+150 ∨ b.p.toNat+1698 ≤ j.toNat) → u.mem j = s.mem j

theorem afterWalk (h : Base s t p xs len b m) (room : Room b.p)
    (ok : finish b.ctx b.p target mid t = .ok gen u) : Result s u b xs := by
  have hi := high h
  have lo := room.low
  have pos : (b.ctx+32).toNat = b.ctx.toNat+32 := u64_add_ofNat_toNat_noWrap (k:=32) (by omega)
  have same : u.readU64 (b.ctx+32) = t.readU64 (b.ctx+32) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j _ lt => post room hi ok j (by omega) (by omega))
  have top : s.stackSp.toNat ≤ 0x400000000 := h.win.view.bank.low
  exact ⟨by rw [same];exact h.win.view.prior,
    fun j ge away => (post room hi ok j (by omega) away).trans (h.win.view.frame.keep j (by omega))⟩

end Program.PlacementIndividualAliasFinish
