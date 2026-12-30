import LaneCashPair

namespace Program.LaneCashReads
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput CollectTable CollectView
open AccountView (dataPtr keyPtr)
open Governance (Env)
variable {s t u : SvmState} {ctx q acc pid domain : Ptr} {xs : List Raw} {used : List Key}
  {k dom : Key} {x : Raw} {e : Env}
open CollectShardCheck (Valid Links)
open CollectShard (Derived)
variable {slot : Ptr} {market : UInt32}
open LaneCashWire (Accounts)
open LaneCashPlan (load)
open LaneCashSchema (valid)
variable {a : Accounts} {l pool : Raw} {lk pk : Key}
open LaneCashLocate (Services Loaded)
open CollectPoolLocator (Located Sized)
variable {la pa : Ptr} {D : CollectPoolLocator.Layout}
open LaneCashPlan (funds pay AccountsPaid)
open LaneCashWire (money)
open WideMemory (value)
open LaneCashDebt (charge dust)
variable {d f : Nat} {ip : Ptr}

structure Bill (s : SvmState) (ctx : Ptr) (d f : Nat) : Prop where
  cost : (s.readU64 (ctx+144)).toNat = charge d f
  due : value s (ctx+208) = d
  surplus : value s (ctx+224) = dust d f

theorem keep (v : View s ctx xs used) (fr : Effect s t ctx 200)
    (low : ctx.toNat+472 ≤ 0x400000000) (b : Bill s ctx d f) : Bill t ctx d f := by
  have start := v.lo
  have a : (ctx+144).toNat = ctx.toNat+144 := u64_add_ofNat_toNat_noWrap (k:=144) (by omega)
  have c : (ctx+208).toNat = ctx.toNat+208 := u64_add_ofNat_toNat_noWrap (k:=208) (by omega)
  have e : (ctx+224).toNat = ctx.toNat+224 := u64_add_ofNat_toNat_noWrap (k:=224) (by omega)
  have word : t.readU64 (ctx+144) = s.readU64 (ctx+144) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j _ _ => fr.keep j (by omega) (.inr (by omega)))
  have wide (q : Ptr) (lo : ctx.toNat+40 ≤ q.toNat) (hi : q.toNat+16 ≤ 2^64) :
      value t q = value s q :=
    WideMemory.unchanged hi (fun j _ _ => fr.keep j (by omega) (.inr (by omega)))
  exact ⟨by rw [word,b.cost],(wide _ (by omega) (by omega)).trans b.due,
    (wide _ (by omega) (by omega)).trans b.surplus⟩

theorem inputs (h : Services s ctx slot xs used e a lk pk market)
    (ok : load e a xs = some (l,pool)) (out : Loaded s u ctx slot xs used l pool la pa)
    (low : ctx.toNat+472 ≤ 0x400000000) (b : Bill s ctx d f) :
    LaneCashJournal.Reads u ctx (dataPtr la) (dataPtr pa) (funds l pool) d f := by
  obtain ⟨lenL,lenP,_,_⟩ := LaneCashPair.sizes ok h.keys
  have data := keep h.view out.effect low b
  have height : u.stackSp.toNat ≤ 0x400000000 := by
    have := out.view.lo
    omega
  have li : BytesAt u (dataPtr la) l.data := (CollectTable.image out.ledger height).bytes
  have pi : BytesAt u (dataPtr pa) pool.data := (CollectTable.image out.shard height).bytes
  exact ⟨read64 li 44 (by omega),read64 li 52 (by omega),read64 li 60 (by omega),
    read64 li 68 (by omega),WideMemory.read pi 48 (by omega),WideMemory.read pi 64 (by omega),
    read64 pi 80 (by omega),data.cost,data.due,data.surplus⟩

theorem failed (bad : LaneCashLocate.Failed s ctx (ip+53)) (pos : value s (ctx+208) ≠ 0) :
    ∃ code t, LaneCashPool.post ctx ip s = .err code t ∧ traceOf t = traceOf s := by
  rw [LaneCashJournal.positive pos,LaneCashJournal.locate]
  rcases bad with ⟨code,t,fail,quiet⟩|⟨code,la,t,u,ok,fail,quiet⟩
  · exact ⟨code,t,CollectSequence.refused fail _,quiet⟩
  · exact ⟨code,u,by rw [CollectSequence.bind ok,CollectSequence.refused fail],quiet⟩

end Program.LaneCashReads
