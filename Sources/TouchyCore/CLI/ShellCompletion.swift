import Foundation

public enum ShellCompletion: String, CaseIterable, Sendable {
    case bash
    case zsh
    case fish

    public struct CommandSpec: Sendable, Equatable {
        public let name: String
        public let summary: String
    }

    public struct ConfigKeySpec: Sendable, Equatable {
        public enum ValueKind: Sendable, Equatable {
            case bool
            case action
            case number(String)
        }

        public let key: String
        public let summary: String
        public let valueKind: ValueKind
    }

    public static let commands: [CommandSpec] = [
        CommandSpec(name: "status", summary: "Show live app, permission, trackpad, and edge status"),
        CommandSpec(name: "enable", summary: "Enable Touchy globally or for an edge"),
        CommandSpec(name: "disable", summary: "Disable Touchy globally or for an edge"),
        CommandSpec(name: "toggle", summary: "Toggle Touchy globally or for an edge"),
        CommandSpec(name: "bind", summary: "Bind a trackpad edge to an action"),
        CommandSpec(name: "unbind", summary: "Unbind a trackpad edge"),
        CommandSpec(name: "config", summary: "Inspect or modify Touchy configuration"),
        CommandSpec(name: "start", summary: "Launch Touchy.app"),
        CommandSpec(name: "quit", summary: "Stop Touchy.app"),
        CommandSpec(name: "monitor", summary: "Stream live edge gesture events"),
        CommandSpec(name: "completions", summary: "Print shell completion script"),
        CommandSpec(name: "version", summary: "Print Touchy version"),
        CommandSpec(name: "help", summary: "Show usage help"),
    ]

    public static let configSubcommands: [CommandSpec] = [
        CommandSpec(name: "path", summary: "Print config file path"),
        CommandSpec(name: "show", summary: "Print config JSON"),
        CommandSpec(name: "get", summary: "Get a config value"),
        CommandSpec(name: "set", summary: "Set a config value"),
        CommandSpec(name: "reset", summary: "Reset config to defaults"),
    ]

    public static var configKeys: [ConfigKeySpec] {
        var keys: [ConfigKeySpec] = [
            ConfigKeySpec(key: "enabled", summary: "Enable or disable Touchy globally", valueKind: .bool),
            ConfigKeySpec(key: "tuning.edgeWidth", summary: "Edge strip width fraction (0.03..0.20)", valueKind: .number("0.03..0.20")),
            ConfigKeySpec(key: "tuning.cornerMargin", summary: "Corner exclusion margin (0.0..0.20)", valueKind: .number("0.0..0.20")),
            ConfigKeySpec(key: "tuning.deadzone", summary: "Engagement travel deadzone (0.01..0.12)", valueKind: .number("0.01..0.12")),
            ConfigKeySpec(key: "tuning.maxAngleDegrees", summary: "Max angle from edge axis in degrees (10..60)", valueKind: .number("10..60")),
            ConfigKeySpec(key: "tuning.palmMaxAxisMM", summary: "Palm rejection threshold in mm (14..40)", valueKind: .number("14..40")),
            ConfigKeySpec(key: "feedback.showHUD", summary: "Show edge HUD pill during slides", valueKind: .bool),
            ConfigKeySpec(key: "feedback.haptics", summary: "Play haptic tick at 0% and 100%", valueKind: .bool),
        ]
        for edge in TrackpadEdge.allCases {
            let name = edge.rawValue
            keys.append(contentsOf: [
                ConfigKeySpec(key: "edges.\(name).enabled", summary: "Enable \(name) edge", valueKind: .bool),
                ConfigKeySpec(key: "edges.\(name).action", summary: "Action for \(name) edge", valueKind: .action),
                ConfigKeySpec(key: "edges.\(name).sensitivity", summary: "Sensitivity for \(name) edge (0.2..3.0)", valueKind: .number("0.2..3.0")),
                ConfigKeySpec(key: "edges.\(name).invert", summary: "Invert \(name) edge direction", valueKind: .bool),
            ])
        }
        return keys
    }

    public var filename: String {
        switch self {
        case .bash: return "touchy.bash"
        case .zsh: return "_touchy"
        case .fish: return "touchy.fish"
        }
    }

    public var script: String {
        switch self {
        case .bash: return bashScript
        case .zsh: return zshScript
        case .fish: return fishScript
        }
    }

    private var bashScript: String {
        let topLevel = (Self.commands.map(\.name) + ["--version", "-v", "--help", "-h"]).joined(separator: " ")
        let edges = TrackpadEdge.allCases.map(\.rawValue).joined(separator: " ")
        let actions = ActionID.builtIn.map(\.rawValue).joined(separator: " ")
        let configActions = (ActionID.builtIn.map(\.rawValue) + ["none"]).joined(separator: " ")
        let configSubs = Self.configSubcommands.map(\.name).joined(separator: " ")
        let keys = Self.configKeys.map(\.key).joined(separator: " ")
        let shells = Self.allCases.map(\.rawValue).joined(separator: " ")
        let boolKeys = Self.configKeys
            .filter { $0.valueKind == .bool }
            .map(\.key)
            .joined(separator: "|")
        let actionKeys = Self.configKeys
            .filter { $0.valueKind == .action }
            .map(\.key)
            .joined(separator: "|")

        return """
        _touchy() {
            local cur="${COMP_WORDS[COMP_CWORD]}"
            local prev=""
            if (( COMP_CWORD > 0 )); then
                prev="${COMP_WORDS[COMP_CWORD-1]}"
            fi
            local cmd="${COMP_WORDS[1]-}"
            local sub="${COMP_WORDS[2]-}"
            local key="${COMP_WORDS[3]-}"
            local words=""
            COMPREPLY=()

            if (( COMP_CWORD == 1 )); then
                words="\(topLevel)"
            else
                case "$cmd" in
                    status)
                        if (( COMP_CWORD == 2 )); then
                            words="--json"
                        fi
                        ;;
                    enable|disable|toggle|unbind)
                        if (( COMP_CWORD == 2 )); then
                            words="\(edges)"
                        fi
                        ;;
                    bind)
                        if (( COMP_CWORD == 2 )); then
                            words="\(edges)"
                        elif (( COMP_CWORD == 3 )); then
                            words="\(actions)"
                        else
                            case "$prev" in
                                --sensitivity|-s)
                                    return 0
                                    ;;
                                *)
                                    words="--sensitivity -s --invert --no-invert --disabled"
                                    ;;
                            esac
                        fi
                        ;;
                    config)
                        if (( COMP_CWORD == 2 )); then
                            words="\(configSubs)"
                        elif (( COMP_CWORD == 3 )); then
                            case "$sub" in
                                get|set)
                                    words="\(keys)"
                                    ;;
                            esac
                        elif (( COMP_CWORD == 4 )) && [[ "$sub" == "set" ]]; then
                            case "$key" in
                                \(boolKeys))
                                    words="true false"
                                    ;;
                                \(actionKeys))
                                    words="\(configActions)"
                                    ;;
                            esac
                        fi
                        ;;
                    monitor)
                        if (( COMP_CWORD == 2 )); then
                            words="--raw"
                        fi
                        ;;
                    completions|completion)
                        if (( COMP_CWORD == 2 )); then
                            words="\(shells)"
                        fi
                        ;;
                esac
            fi

            if [[ -n "$words" ]]; then
                local candidate
                while IFS= read -r candidate; do
                    COMPREPLY+=("$candidate")
                done < <(compgen -W "$words" -- "$cur")
            fi
        }
        complete -F _touchy touchy
        """
    }

    private var zshScript: String {
        let edges = TrackpadEdge.allCases.map(\.rawValue).joined(separator: " ")
        let actions = ActionID.builtIn.map(\.rawValue).joined(separator: " ")
        let configActions = (ActionID.builtIn.map(\.rawValue) + ["none"]).joined(separator: " ")
        let shells = Self.allCases.map(\.rawValue).joined(separator: " ")

        let commandEntries = Self.commands.map { cmd in
            "                '\(escapeZsh(cmd.name)):\(escapeZsh(cmd.summary))'"
        }.joined(separator: "\n")

        let configSubEntries = Self.configSubcommands.map { sub in
            "                                '\(escapeZsh(sub.name)):\(escapeZsh(sub.summary))'"
        }.joined(separator: "\n")

        let configKeyEntries = Self.configKeys.map { spec in
            "        '\(escapeZsh(spec.key)):\(escapeZsh(spec.summary))'"
        }.joined(separator: "\n")

        let boolKeys = Self.configKeys
            .filter { $0.valueKind == .bool }
            .map(\.key)
            .joined(separator: "|")
        let actionKeys = Self.configKeys
            .filter { $0.valueKind == .action }
            .map(\.key)
            .joined(separator: "|")
        let numberCases = Self.configKeys.compactMap { spec -> String? in
            guard case let .number(range) = spec.valueKind else { return nil }
            return [
                "                                            \(spec.key))",
                "                                                _message \"number (\(range))\"",
                "                                                ;;",
            ].joined(separator: "\n")
        }.joined(separator: "\n")

        return """
        #compdef touchy

        _touchy_config_keys() {
            local -a keys
            keys=(
        \(configKeyEntries)
            )
            _describe 'config key' keys
        }

        _touchy() {
            local context state state_descr line
            typeset -A opt_args

            _arguments -C \\
                '(-h --help)'{-h,--help}'[Show usage help]' \\
                '(-v --version)'{-v,--version}'[Print Touchy version]' \\
                '1:command:->command' \\
                '*::arg:->args'

            case $state in
                command)
                    local -a commands
                    commands=(
        \(commandEntries)
                    )
                    _describe 'command' commands
                    ;;
                args)
                    case $line[1] in
                        status)
                            _arguments '--json[Output machine-readable JSON]'
                            ;;
                        enable|disable|toggle|unbind)
                            _arguments '1:edge:(\(edges))'
                            ;;
                        bind)
                            _arguments \\
                                '1:edge:(\(edges))' \\
                                '2:action:(\(actions))' \\
                                '(-s --sensitivity)'{-s,--sensitivity}'[Slide travel multiplier (0.2..3.0)]:sensitivity:_message "number (0.2..3.0)"' \\
                                '(--invert --no-invert)--invert[Invert slide direction]' \\
                                '(--invert --no-invert)--no-invert[Use default slide direction]' \\
                                '--disabled[Create binding in disabled state]'
                            ;;
                        config)
                            local curcontext="$curcontext"
                            _arguments -C \\
                                '1:subcommand:->config_sub' \\
                                '*::arg:->config_args'
                            case $state in
                                config_sub)
                                    local -a subcommands
                                    subcommands=(
        \(configSubEntries)
                                    )
                                    _describe 'config subcommand' subcommands
                                    ;;
                                config_args)
                                    case $line[1] in
                                        get)
                                            _arguments '1:config key:_touchy_config_keys'
                                            ;;
                                        set)
                                            _arguments -C \\
                                                '1:config key:_touchy_config_keys' \\
                                                '2:value:->config_value'
                                            if [[ $state == config_value ]]; then
                                                case $line[1] in
                                                    \(boolKeys))
                                                        compadd -- true false
                                                        ;;
                                                    \(actionKeys))
                                                        compadd -- \(configActions)
                                                        ;;
        \(numberCases)
                                                esac
                                            fi
                                            ;;
                                    esac
                                    ;;
                            esac
                            ;;
                        monitor)
                            _arguments '--raw[Include raw touch contact coordinates]'
                            ;;
                        completions|completion)
                            _arguments '1:shell:(\(shells))'
                            ;;
                    esac
                    ;;
            esac
        }

        _touchy "$@"
        """
    }

    private var fishScript: String {
        let edges = TrackpadEdge.allCases.map(\.rawValue).joined(separator: " ")
        let actions = ActionID.builtIn.map(\.rawValue).joined(separator: " ")
        let configActions = (ActionID.builtIn.map(\.rawValue) + ["none"]).joined(separator: " ")
        let shells = Self.allCases.map(\.rawValue).joined(separator: " ")

        let boolKeys = Self.configKeys
            .filter { $0.valueKind == .bool }
            .map(\.key)
            .joined(separator: " ")
        let actionKeys = Self.configKeys
            .filter { $0.valueKind == .action }
            .map(\.key)
            .joined(separator: " ")

        let commandLines = Self.commands.map { cmd in
            "complete -c touchy -n __touchy_after -a '\(escapeFish(cmd.name))' -d '\(escapeFish(cmd.summary))'"
        }.joined(separator: "\n")

        let configSubLines = Self.configSubcommands.map { sub in
            "complete -c touchy -n '__touchy_after config' -a '\(escapeFish(sub.name))' -d '\(escapeFish(sub.summary))'"
        }.joined(separator: "\n")

        let configGetKeyLines = Self.configKeys.map { spec in
            "complete -c touchy -n '__touchy_after config get' -a '\(escapeFish(spec.key))' -d '\(escapeFish(spec.summary))'"
        }.joined(separator: "\n")

        let configSetKeyLines = Self.configKeys.map { spec in
            "complete -c touchy -n '__touchy_after config set' -a '\(escapeFish(spec.key))' -d '\(escapeFish(spec.summary))'"
        }.joined(separator: "\n")

        return """
        function __touchy_after
            set -l tokens (commandline -opc)
            set -e tokens[1]
            test (count $tokens) -eq (count $argv); and test "$tokens" = "$argv"
        end

        function __touchy_bind_action
            set -l tokens (commandline -opc)
            set -e tokens[1]
            test (count $tokens) -eq 2; and test "$tokens[1]" = bind
        end

        function __touchy_bind_options
            set -l tokens (commandline -opc)
            set -e tokens[1]
            test (count $tokens) -ge 3; or return 1
            test "$tokens[1]" = bind; or return 1
            not contains -- $tokens[-1] -s --sensitivity
        end

        function __touchy_config_set_bool
            set -l tokens (commandline -opc)
            set -e tokens[1]
            test (count $tokens) -eq 3; and test "$tokens[1]" = config; and test "$tokens[2]" = set; or return 1
            contains -- $tokens[3] \(boolKeys)
        end

        function __touchy_config_set_action
            set -l tokens (commandline -opc)
            set -e tokens[1]
            test (count $tokens) -eq 3; and test "$tokens[1]" = config; and test "$tokens[2]" = set; or return 1
            contains -- $tokens[3] \(actionKeys)
        end

        complete -c touchy -f
        complete -c touchy -n __touchy_after -s h -l help -d 'Show usage help'
        complete -c touchy -n __touchy_after -s v -l version -d 'Print Touchy version'
        \(commandLines)

        complete -c touchy -n '__touchy_after status' -l json -d 'Output machine-readable JSON'
        complete -c touchy -n '__touchy_after enable' -a '\(edges)'
        complete -c touchy -n '__touchy_after disable' -a '\(edges)'
        complete -c touchy -n '__touchy_after toggle' -a '\(edges)'
        complete -c touchy -n '__touchy_after unbind' -a '\(edges)'

        complete -c touchy -n '__touchy_after bind' -a '\(edges)'
        complete -c touchy -n __touchy_bind_action -a '\(actions)'
        complete -c touchy -n __touchy_bind_options -s s -l sensitivity -r -d 'Slide travel multiplier (0.2..3.0)'
        complete -c touchy -n __touchy_bind_options -l invert -d 'Invert slide direction'
        complete -c touchy -n __touchy_bind_options -l no-invert -d 'Use default slide direction'
        complete -c touchy -n __touchy_bind_options -l disabled -d 'Create binding in disabled state'

        \(configSubLines)
        \(configGetKeyLines)
        \(configSetKeyLines)
        complete -c touchy -n __touchy_config_set_bool -a 'true false'
        complete -c touchy -n __touchy_config_set_action -a '\(configActions)'

        complete -c touchy -n '__touchy_after monitor' -l raw -d 'Include raw touch contact coordinates'
        complete -c touchy -n '__touchy_after completions' -a '\(shells)'
        complete -c touchy -n '__touchy_after completion' -a '\(shells)'
        """
    }

    private func escapeZsh(_ value: String) -> String {
        value
            .replacingOccurrences(of: "'", with: "'\\''")
            .replacingOccurrences(of: ":", with: "\\:")
    }

    private func escapeFish(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "'", with: "\\'")
    }
}
