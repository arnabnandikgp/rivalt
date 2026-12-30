import LaneCashThrough

namespace Program.LaneCashPriorState
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts)
open LaneCashPayRun (Refusal)
open Governance (Env)
open LaneCashIdle (inactive)
open CollectPoolLocator (Layout)
open LaneCashBank (Bank)
open LaneCashPageNames (data)
open LaneCashProvision (Original)
open LaneCashWindow (Window)
open LaneCashMigration (Mode)
open LaneCashPrevious (Prefix)
open LaneCashOldFrame (Outside)
open LaneCashLeg (spent)
variable {s t z : SvmState} {ctx ip r layout m keyPtr j : Ptr} {a : Accounts} {rows : List Raw}
    {e : Env} {k : Key} {D : Layout} {out : Venue.Tick.Change} {older : List Key}

structure Prior (D : Layout) (z s : SvmState) (ctx ip : Ptr) (a : Accounts)
    (rows : List Raw) (e : Env) (older : List Key) : Prop where
  mode : Mode D z s ctx ip a rows e older
  valid : LaneCashPrior.valid e a rows
  bank : Bank D s ctx rows older
  align : s.stackSp.toNat % 8 = z.stackSp.toNat % 8
  level : s.stackSp.toNat ≤ z.stackSp.toNat ∧ z.stackSp.toNat ≤ s.stackSp.toNat+624
  trace : traceOf s = traceOf z
  keep : ∀ j : Ptr, z.stackSp.toNat ≤ j.toNat → Outside ctx j → s.mem j = z.mem j

theorem cost (s : SvmState) (ip : Ptr) : spent s ip ≤ 48 := by
  unfold spent CollectPosition.used
  split <;> decide

theorem decision (pre : Prefix z ctx ip r layout a) (bank : Bank D z ctx rows [])
    (window : Window D rows) (high : 0x400000000 ≤ D.base)
    (svc : ¬inactive a → LaneCashOldVisit.Service z ctx ip r layout a e rows) :
    (∃ older s, LaneCashRisk.previous ctx ip r layout z = .ok () s ∧
      Prior D z s ctx ip a rows e older) ∨
    (¬LaneCashPrior.valid e a rows ∧ Refusal z (LaneCashRisk.previous ctx ip r layout)) := by
  have used := cost z ip
  by_cases off : inactive a
  · rcases LaneCashPrevious.inactiveDecision (e:=e) (rows:=rows) pre off with ⟨ok,s,run,eff⟩|no
    · have lo := bank.view.lo
      have hi := bank.low
      have level := eff.level
      have afterBank := LaneCashCarry.carry (t:=s) window bank ⟨by omega,
        fun j ge => eff.keep j (by omega) (by omega),fun j ge lt => eff.keep j (by omega) (by omega)⟩
      exact Or.inl ⟨[],s,run,Or.inl ⟨off,rfl,ok,eff.absent⟩,ok,afterBank,by unfold spent CollectPosition.used at level;split at level <;> omega,
        ⟨by omega,by omega⟩,
        eff.trace,fun j ge out => eff.keep j ge out.2.1⟩
    · exact Or.inr no
  · rcases LaneCashLivePrior.decision pre off bank (svc off) with ⟨k,s,run,live⟩|no
    · have level := live.effect.level
      exact Or.inl ⟨[k],s,run,Or.inr ⟨off,k,rfl,live⟩,live.valid,live.bank,
        by unfold spent CollectPosition.used at level;split at level <;> omega,⟨by omega,by omega⟩,
        live.effect.trace,live.effect.keep⟩
    · exact Or.inr no

theorem updated (h : Prior D z s ctx ip a rows e older)
    (orig : Original D z ctx m ip r keyPtr a) (room : 2352 ≤ z.stackSp.toNat)
    (data : BytesAt z layout a.layout.data) (left : ip.toNat+157 ≤ layout.toNat) :
    Original D s ctx m ip r keyPtr a ∧ 1728 ≤ s.stackSp.toNat ∧
    BytesAt s layout a.layout.data := by
  have below := orig.below
  obtain ⟨hi,low,mid,key,last,endAt⟩ := orig.bounds
  have level := h.level
  have fixed (j : Ptr) (high : m.toNat ≤ j.toNat) : s.mem j = z.mem j :=
    h.keep j (by omega) (by unfold Outside;omega)
  have off : (ctx+16).toNat = ctx.toNat+16 := u64_add_ofNat_toNat_noWrap (k:=16) (by omega)
  have ptr : s.readU64 (ctx+16) = z.readU64 (ctx+16) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt => h.keep j (by omega) (by unfold Outside;omega))
  exact ⟨⟨orig.bounds,by omega,by omega,orig.shape,ptr.trans orig.ptr,
    FundEvent.move orig.key (fun j _ _ => fixed j (by omega)),
    FundEvent.move orig.record (fun j _ _ => fixed j (by omega)),
    FundEvent.move orig.margin (fun j ge _ => fixed j ge),
    FundEvent.move orig.position (fun j _ _ => fixed j (by omega))⟩,by omega,
    FundEvent.move data (fun j _ _ => fixed j (by omega))⟩

end Program.LaneCashPriorState
